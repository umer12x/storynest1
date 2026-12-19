"""
StoryNest Dataset Downloader & Splitter (Domain-Matched to StoryNest App)
========================================================================
Downloads 3 real, StoryNest-domain-matched public datasets from Hugging Face Hub
and stores strictly separated `train.csv`, `val.csv`, and `unseen_test.csv` files
directly inside `./storynest_datasets/<model_folder>/` right beside the model scripts:

  1. `safety_roberta/`      -> `SalKhan12/prompt-safety-dataset`
     Real AI user prompts labeled Safe (0) vs Unsafe (1) across violence, self-harm,
     profanity, harassment, illegal/harmful requests + safe educational prompts.
  2. `vocab_t5_simplifier/` -> `hasankursun/age-specific-text-simplification`
     `original_text` -> `simplified_age_5` (rewrites complex adult prose into Age-5
     children's reading level, directly matching StoryNest's Age-6 Vocab Agent).
  3. `emotion_distilbert/`  -> `abotresol/emotion-story-corpora` (`single_emotion`)
     Real story passages annotated with narrative emotions mapped cleanly to
     DistilBERT's 6 classes: sadness, joy, love, anger, fear, surprise.

(Stored in `storynest_datasets/` rather than `datasets/` so Python never shadows
the Hugging Face `datasets` package on import.)
"""

import argparse
import csv
import json
import os
import random
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Any, Dict, List


STORY_EMOTION_MAP = {
    "sad": ("sadness", 0),
    "guilty": ("sadness", 0),
    "happy": ("joy", 1),
    "inspired": ("joy", 1),
    "proud": ("joy", 1),
    "calm": ("joy", 1),
    "loving": ("love", 2),
    "angry": ("anger", 3),
    "afraid": ("fear", 4),
    "nervous": ("fear", 4),
    "desperate": ("fear", 4),
    "surprised": ("surprise", 5),
}


DATASET_SPECS = {
    "safety": {
        "folder": "safety_roberta",
        "hf_dataset": "SalKhan12/prompt-safety-dataset",
        "hf_config": "default",
        "train_split": "train",
        "val_split": None,  # 85/15 split carved from train; held-out `test` split untouched
        "unseen_split": "test",
    },
    "vocab": {
        "folder": "vocab_t5_simplifier",
        "hf_dataset": "hasankursun/age-specific-text-simplification",
        "hf_config": "default",
        "train_split": "train",
        "val_split": None,  # 85/15 split carved from train; held-out `validation` split untouched
        "unseen_split": "validation",
    },
    "emotion": {
        "folder": "emotion_distilbert",
        "hf_dataset": "abotresol/emotion-story-corpora",
        "hf_config": "single_emotion",
        "train_split": "train",
        "val_split": None,
        "unseen_split": None,  # strided & shuffled across all 18,944 story rows with zero overlap
    },
}


def _hf_api_get_rows(dataset: str, config: str, split: str, offset: int, length: int) -> List[Dict[str, Any]]:
    params = urllib.parse.urlencode({
        "dataset": dataset,
        "config": config,
        "split": split,
        "offset": offset,
        "length": length,
    })
    url = f"https://datasets-server.huggingface.co/rows?{params}"
    payload = None
    for attempt in range(8):
        req = urllib.request.Request(url, headers={"User-Agent": "StoryNest-DatasetPrep/2.0"})
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
            break
        except urllib.error.HTTPError as err:
            if err.code in (429, 500, 502, 503, 504) and attempt < 7:
                wait_sec = float(err.headers.get("Retry-After", 6.0 * (attempt + 1)))
                time.sleep(min(wait_sec, 65.0))
                continue
            raise
        except (urllib.error.URLError, TimeoutError):
            if attempt < 7:
                time.sleep(4.0 * (attempt + 1))
                continue
            raise
    return [item["row"] for item in (payload.get("rows", []) if payload else [])]


def _fetch_rows_via_hf_api(dataset: str, config: str, split: str, total_rows: int) -> List[Dict[str, Any]]:
    rows: List[Dict[str, Any]] = []
    offset = 0
    while offset < total_rows:
        length = min(100, total_rows - offset)
        batch = _hf_api_get_rows(dataset, config, split, offset, length)
        if not batch:
            break
        rows.extend(batch)
        offset += len(batch)
        time.sleep(0.45)
    return rows


def _fetch_strided_story_emotion_rows(total_needed: int) -> List[Dict[str, Any]]:
    """
    `abotresol/emotion-story-corpora` is grouped sequentially by emotion across 18,944 rows.
    Stride evenly across the full dataset so every emotion class is represented fairly.
    """
    try:
        from datasets import load_dataset  # type: ignore

        ds = load_dataset("abotresol/emotion-story-corpora", "single_emotion", split="train")
        ds = ds.shuffle(seed=42)
        return [dict(ds[i]) for i in range(min(total_needed, len(ds)))]
    except Exception:
        rows: List[Dict[str, Any]] = []
        step = max(120, 18800 // max(1, (total_needed // 100) + 1))
        for offset in range(0, 18800, step):
            batch = _hf_api_get_rows("abotresol/emotion-story-corpora", "single_emotion", "train", offset, 100)
            if not batch:
                break
            rows.extend(batch)
            time.sleep(0.45)
            if len(rows) >= total_needed:
                break
        rng = random.Random(42)
        rng.shuffle(rows)
        return rows[:total_needed]


def _load_split_rows(dataset: str, config: str, split: str, count: int) -> List[Dict[str, Any]]:
    try:
        from datasets import load_dataset  # type: ignore

        cfg = None if config == "default" else config
        ds = load_dataset(dataset, cfg, split=f"{split}[:{count}]")
        return [dict(row) for row in ds]
    except Exception:
        return _fetch_rows_via_hf_api(dataset, config, split, count)


def _normalize_row(model_key: str, row: Dict[str, Any]) -> Dict[str, Any]:
    if model_key == "safety":
        return {
            "text": str(row["text"]),
            "label": int(row["label"]),
            "category": str(row.get("content_category") or "safe"),
        }
    if model_key == "vocab":
        src = str(row.get("original_text") or row.get("source") or "")
        tgt = str(row.get("simplified_age_5") or row.get("simplified_age_4") or row.get("target") or "")
        return {"source": src, "target": tgt}
    raw_emo = str(row.get("emotion", "")).strip().lower()
    mapped_name, mapped_id = STORY_EMOTION_MAP.get(raw_emo, ("joy", 1))
    return {
        "text": str(row["text"]),
        "label": mapped_id,
        "emotion_name": mapped_name,
        "story_sub_emotion": raw_emo,
    }


def _write_csv(path: str, rows: List[Dict[str, Any]]) -> None:
    if not rows:
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        writer.writeheader()
        writer.writerows(rows)


def prepare_model_dataset(
    model_key: str,
    datasets_dir: str = "./storynest_datasets",
    train_limit: int = 3000,
    val_limit: int = 600,
    unseen_limit: int = 500,
    force: bool = False,
) -> Dict[str, Any]:
    spec = DATASET_SPECS[model_key]
    folder = os.path.join(datasets_dir, spec["folder"])
    os.makedirs(folder, exist_ok=True)

    train_csv = os.path.join(folder, "train.csv")
    val_csv = os.path.join(folder, "val.csv")
    unseen_csv = os.path.join(folder, "unseen_test.csv")

    if not force and all(os.path.exists(p) for p in (train_csv, val_csv, unseen_csv)):
        return {
            "hf_dataset": spec["hf_dataset"],
            "folder": folder,
            "status": "cached_in_project",
            "train_csv": train_csv,
            "val_csv": val_csv,
            "unseen_test_csv": unseen_csv,
        }

    print(f"📥 Downloading `{spec['hf_dataset']}` -> {folder}/ ...", flush=True)

    if model_key == "emotion":
        total_needed = train_limit + val_limit + unseen_limit
        all_rows = [_normalize_row("emotion", r) for r in _fetch_strided_story_emotion_rows(total_needed)]
        train_rows = all_rows[:train_limit]
        val_rows = all_rows[train_limit : train_limit + val_limit]
        unseen_rows = all_rows[train_limit + val_limit : train_limit + val_limit + unseen_limit]
    else:
        raw_train = [
            _normalize_row(model_key, r)
            for r in _load_split_rows(spec["hf_dataset"], spec["hf_config"], spec["train_split"], train_limit)
        ]
        rng = random.Random(42)
        indices = list(range(len(raw_train)))
        rng.shuffle(indices)
        n_val = max(1, int(len(raw_train) * 0.15))
        val_rows = [raw_train[i] for i in indices[:n_val]]
        train_rows = [raw_train[i] for i in indices[n_val:]]

        effective_unseen = min(unseen_limit, 200) if model_key == "vocab" else unseen_limit
        unseen_rows = [
            _normalize_row(model_key, r)
            for r in _load_split_rows(spec["hf_dataset"], spec["hf_config"], spec["unseen_split"], effective_unseen)
        ]

    _write_csv(train_csv, train_rows)
    _write_csv(val_csv, val_rows)
    _write_csv(unseen_csv, unseen_rows)

    info = {
        "hf_dataset": spec["hf_dataset"],
        "folder": folder,
        "train_rows": len(train_rows),
        "val_rows": len(val_rows),
        "unseen_test_rows": len(unseen_rows),
        "train_csv": train_csv,
        "val_csv": val_csv,
        "unseen_test_csv": unseen_csv,
    }
    print(
        f"  ✅ Saved {spec['folder']} ({spec['hf_dataset']}): "
        f"train.csv ({len(train_rows)}), val.csv ({len(val_rows)}), unseen_test.csv ({len(unseen_rows)})",
        flush=True,
    )
    return info


def main():
    parser = argparse.ArgumentParser(description="Download & Store StoryNest-Matched Datasets in Project Directory")
    parser.add_argument("--model", type=str, default="all", choices=["safety", "vocab", "emotion", "all"])
    parser.add_argument("--datasets-dir", type=str, default="./storynest_datasets", help="Project-local directory to store datasets")
    parser.add_argument("--max-train-samples", type=int, default=3000)
    parser.add_argument("--val-samples", type=int, default=600)
    parser.add_argument("--unseen-samples", type=int, default=500)
    parser.add_argument("--force", action="store_true", help="Re-download even if CSV files already exist")
    args = parser.parse_args()

    os.makedirs(args.datasets_dir, exist_ok=True)
    selected = ["safety", "vocab", "emotion"] if args.model == "all" else [args.model]
    manifest = {}
    for key in selected:
        manifest[key] = prepare_model_dataset(
            key,
            datasets_dir=args.datasets_dir,
            train_limit=args.max_train_samples,
            val_limit=args.val_samples,
            unseen_limit=args.unseen_samples,
            force=args.force,
        )

    manifest_path = os.path.join(args.datasets_dir, "dataset_manifest.json")
    with open(manifest_path, "w", encoding="utf-8") as mf:
        json.dump(manifest, mf, indent=2)
    print(f"\n📦 All StoryNest-matched datasets stored in `{args.datasets_dir}/` (manifest: {manifest_path})", flush=True)


if __name__ == "__main__":
    main()
