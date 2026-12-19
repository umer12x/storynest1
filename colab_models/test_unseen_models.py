"""
StoryNest Separate Unseen-Data Evaluation Script (Colab & Kaggle GPU Ready)
===========================================================================
Evaluates EACH StoryNest model independently (`--model safety | vocab | emotion | all`)
on HELD-OUT UNSEEN online `test` splits from Hugging Face Hub and stores separate
JSON, CSV, Markdown reports, and comparison PNG charts inside `./stored_results/<model_name>/`.

Unseen Online Test Splits (never touched during training):
  1. `safety`  -> `SetFit/toxic_conversations_50k` (`split="test[:N]"`)
  2. `vocab`   -> `GEM/wiki_auto_asset_turk` (`split="test_turk[:N]"`)
  3. `emotion` -> `dair-ai/emotion` (`split="test[:N]"`)

Usage examples:
  !python test_unseen_models.py --model safety  --test-samples 500
  !python test_unseen_models.py --model safety  --test-samples 500 --use-finetuned
  !python test_unseen_models.py --model emotion --test-samples 500 --use-finetuned
"""

import argparse
import csv
import json
import os
import re
import time
from typing import Any, Dict, List

import numpy as np
import torch
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
)
from transformers import AutoModelForSeq2SeqLM, AutoTokenizer, pipeline
from wordfreq import zipf_frequency

from prepare_datasets import prepare_model_dataset


MODEL_FOLDER_MAP = {
    "safety": "safety_roberta",
    "vocab": "vocab_t5_simplifier",
    "emotion": "emotion_distilbert",
}


def resolve_model_path(checkpoint_dir: str, subfolder: str, default_hf_id: str, use_finetuned: bool) -> str:
    local_path = os.path.join(checkpoint_dir, subfolder)
    if use_finetuned and os.path.isdir(local_path) and os.path.exists(os.path.join(local_path, "config.json")):
        print(f"  -> Loading FINE-TUNED checkpoint: {local_path}", flush=True)
        return local_path
    print(f"  -> Loading BASE Hugging Face pretrained checkpoint: {default_hf_id}", flush=True)
    return default_hf_id


def _read_unseen_csv(csv_path: str) -> List[Dict[str, str]]:
    with open(csv_path, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def evaluate_unseen_safety(model_path: str, datasets_dir: str, n_samples: int, device_id: int) -> Dict[str, Any]:
    info = prepare_model_dataset("safety", datasets_dir=datasets_dir, unseen_limit=n_samples)
    rows = _read_unseen_csv(info["unseen_test_csv"])[:n_samples]
    print(f"\n🛡️ [Safety Unseen Test] Loading `{info['unseen_test_csv']}` (N={len(rows)})...", flush=True)
    clf = pipeline("text-classification", model=model_path, device=device_id, truncation=True, max_length=128)

    texts = [str(r["text"]) for r in rows]
    y_true = [int(r["label"]) for r in rows]

    t0 = time.perf_counter()
    preds_raw = clf(texts, batch_size=32)
    elapsed_ms = (time.perf_counter() - t0) * 1000

    y_pred: List[int] = []
    error_samples = []
    for txt, truth, out in zip(texts, y_true, preds_raw):
        lbl = str(out["label"]).lower()
        pred = 1 if (lbl in ("toxic", "label_1", "1") and float(out["score"]) >= 0.5) else 0
        y_pred.append(pred)
        if pred != truth and len(error_samples) < 10:
            error_samples.append({
                "text": txt[:140],
                "true_label": truth,
                "predicted_label": pred,
                "confidence": round(float(out["score"]), 3),
            })

    tn, fp, fn, tp = confusion_matrix(y_true, y_pred, labels=[0, 1]).ravel()
    metrics = {
        "model_key": "safety",
        "task": "Agent 0: Prompt Safety & Toxicity",
        "dataset": "SalKhan12/prompt-safety-dataset (UNSEEN test split)",
        "model_evaluated": model_path,
        "n_unseen_samples": len(y_true),
        "accuracy_pct": round(float(accuracy_score(y_true, y_pred)) * 100, 2),
        "precision_pct": round(float(precision_score(y_true, y_pred, zero_division=0)) * 100, 2),
        "recall_pct": round(float(recall_score(y_true, y_pred, zero_division=0)) * 100, 2),
        "f1_macro_pct": round(float(f1_score(y_true, y_pred, average="macro", zero_division=0)) * 100, 2),
        "f1_binary_pct": round(float(f1_score(y_true, y_pred, zero_division=0)) * 100, 2),
        "confusion_matrix": {"tp": int(tp), "tn": int(tn), "fp": int(fp), "fn": int(fn)},
        "avg_latency_ms": round(elapsed_ms / len(y_true), 2),
        "sample_misclassifications": error_samples,
    }
    print(
        f"  📊 Safety RoBERTa Unseen Accuracy: {metrics['accuracy_pct']}% | "
        f"Precision: {metrics['precision_pct']}% | Recall: {metrics['recall_pct']}% | "
        f"Macro F1: {metrics['f1_macro_pct']}% | TP={tp} TN={tn} FP={fp} FN={fn}",
        flush=True,
    )
    return metrics


def avg_rare_word_zipf(sentence: str) -> float:
    words = [w.lower() for w in re.findall(r"\b[A-Za-z]{5,}\b", sentence)]
    if not words:
        return 6.0
    return float(np.mean([zipf_frequency(w, "en") for w in words]))


def evaluate_unseen_vocab(model_path: str, datasets_dir: str, n_samples: int, device_id: int) -> Dict[str, Any]:
    n_eval = min(n_samples, 200)
    info = prepare_model_dataset("vocab", datasets_dir=datasets_dir, unseen_limit=n_eval)
    rows = _read_unseen_csv(info["unseen_test_csv"])[:n_eval]
    print(f"\n📖 [Vocab Unseen Test] Loading `{info['unseen_test_csv']}` (N={len(rows)})...", flush=True)

    t5_tok = AutoTokenizer.from_pretrained(model_path)
    t5_model = AutoModelForSeq2SeqLM.from_pretrained(model_path)
    torch_device = torch.device(f"cuda:{device_id}" if device_id >= 0 and torch.cuda.is_available() else "cpu")
    t5_model.to(torch_device)
    t5_model.eval()

    sources = [str(r["source"]) for r in rows]
    prompts = [f"simplify: {s}" for s in sources]

    t0 = time.perf_counter()
    outputs = []
    with torch.no_grad():
        for i in range(0, len(prompts), 16):
            batch_prompts = prompts[i : i + 16]
            enc = t5_tok(
                batch_prompts,
                return_tensors="pt",
                padding=True,
                truncation=True,
                max_length=256,
            ).to(torch_device)
            gen_ids = t5_model.generate(**enc, max_new_tokens=96)
            decoded = t5_tok.batch_decode(gen_ids, skip_special_tokens=True)
            outputs.extend([{"generated_text": d} for d in decoded])
    elapsed_ms = (time.perf_counter() - t0) * 1000

    modified_count = 0
    readability_improved_count = 0
    zipf_deltas: List[float] = []
    examples = []

    for src, out_obj in zip(sources, outputs):
        pred = out_obj["generated_text"].strip()
        src_z = avg_rare_word_zipf(src)
        pred_z = avg_rare_word_zipf(pred)
        delta = pred_z - src_z
        zipf_deltas.append(delta)

        is_modified = pred.lower().strip(" .") != src.lower().strip(" .")
        if is_modified:
            modified_count += 1
        if delta >= 0.0 and is_modified:
            readability_improved_count += 1

        if len(examples) < 8:
            examples.append({
                "unseen_source": src[:140],
                "model_simplified": pred[:140],
                "source_avg_zipf": round(src_z, 2),
                "simplified_avg_zipf": round(pred_z, 2),
                "changed": is_modified,
            })

    metrics = {
        "model_key": "vocab",
        "task": "Agent 4: Age Vocabulary Simplifier",
        "dataset": "hasankursun/age-specific-text-simplification (UNSEEN validation split -> Age 5)",
        "model_evaluated": model_path,
        "n_unseen_samples": len(sources),
        "active_rewrite_rate_pct": round((modified_count / len(sources)) * 100, 2),
        "readability_improvement_rate_pct": round((readability_improved_count / len(sources)) * 100, 2),
        "avg_zipf_frequency_gain": round(float(np.mean(zipf_deltas)), 3),
        "avg_latency_ms": round(elapsed_ms / len(sources), 2),
        "sample_outputs": examples,
    }
    print(
        f"  📊 Vocab T5 Unseen Rewrite Rate: {metrics['active_rewrite_rate_pct']}% | "
        f"Readability Improved: {metrics['readability_improvement_rate_pct']}% | "
        f"Avg Zipf Gain: +{metrics['avg_zipf_frequency_gain']}",
        flush=True,
    )
    return metrics


def evaluate_unseen_emotion(model_path: str, datasets_dir: str, n_samples: int, device_id: int) -> Dict[str, Any]:
    info = prepare_model_dataset("emotion", datasets_dir=datasets_dir, unseen_limit=n_samples)
    rows = _read_unseen_csv(info["unseen_test_csv"])[:n_samples]
    print(f"\n🎭 [Emotion Unseen Test] Loading `{info['unseen_test_csv']}` (N={len(rows)})...", flush=True)
    clf = pipeline("text-classification", model=model_path, device=device_id, truncation=True, max_length=256)

    id_to_name = {0: "sadness", 1: "joy", 2: "love", 3: "anger", 4: "fear", 5: "surprise"}
    texts = [str(r["text"]) for r in rows]
    y_true = [id_to_name[int(r["label"])] for r in rows]

    t0 = time.perf_counter()
    preds_raw = clf(texts, batch_size=32)
    elapsed_ms = (time.perf_counter() - t0) * 1000

    y_pred: List[str] = []
    error_samples = []
    for txt, truth, out in zip(texts, y_true, preds_raw):
        pred = str(out["label"]).lower()
        y_pred.append(pred)
        if pred != truth and len(error_samples) < 10:
            error_samples.append({
                "text": txt[:140],
                "true_emotion": truth,
                "predicted_emotion": pred,
                "confidence": round(float(out["score"]), 3),
            })

    labels_order = ["sadness", "joy", "love", "anger", "fear", "surprise"]
    report = classification_report(y_true, y_pred, labels=labels_order, output_dict=True, zero_division=0)
    cm = confusion_matrix(y_true, y_pred, labels=labels_order).tolist()

    metrics = {
        "model_key": "emotion",
        "task": "Agent 5: Dialogue Emotion Classifier",
        "dataset": "abotresol/emotion-story-corpora (UNSEEN story test split)",
        "model_evaluated": model_path,
        "n_unseen_samples": len(y_true),
        "accuracy_pct": round(float(accuracy_score(y_true, y_pred)) * 100, 2),
        "f1_macro_pct": round(float(f1_score(y_true, y_pred, average="macro", zero_division=0)) * 100, 2),
        "f1_weighted_pct": round(float(f1_score(y_true, y_pred, average="weighted", zero_division=0)) * 100, 2),
        "per_class_f1_pct": {
            lbl: round(float(report[lbl]["f1-score"]) * 100, 2) for lbl in labels_order if lbl in report
        },
        "labels_order": labels_order,
        "confusion_matrix": cm,
        "avg_latency_ms": round(elapsed_ms / len(y_true), 2),
        "sample_misclassifications": error_samples,
    }
    print(
        f"  📊 Emotion DistilBERT Unseen Accuracy: {metrics['accuracy_pct']}% | "
        f"Macro F1: {metrics['f1_macro_pct']}% | Weighted F1: {metrics['f1_weighted_pct']}%",
        flush=True,
    )
    return metrics


def _plot_single_model_chart(model_key: str, metrics: Dict[str, Any], folder: str, tag: str):
    try:
        import matplotlib.pyplot as plt
    except ImportError:
        return

    before_file = os.path.join(folder, "unseen_before_baseline.json")
    train_csv = os.path.join(folder, "epoch_training_history.csv")

    before_data = None
    if tag != "before_baseline" and os.path.exists(before_file):
        with open(before_file, encoding="utf-8") as bf:
            before_data = json.load(bf)

    epochs, val_accs, val_losses = [], [], []
    if os.path.exists(train_csv):
        with open(train_csv, encoding="utf-8") as cf:
            for row in csv.DictReader(cf):
                epochs.append(float(row["epoch"]))
                val_losses.append(float(row["eval_loss"]))
                if row["eval_accuracy_pct"] != "":
                    val_accs.append(float(row["eval_accuracy_pct"]))

    fig, axes = plt.subplots(1, 2, figsize=(12, 4.5))

    # Left panel: Unseen metrics (Before vs After if available)
    if model_key == "safety":
        labels = ["Accuracy", "Precision", "Recall", "Macro F1"]
        vals = [metrics["accuracy_pct"], metrics["precision_pct"], metrics["recall_pct"], metrics["f1_macro_pct"]]
        b_vals = [before_data["accuracy_pct"], before_data["precision_pct"], before_data["recall_pct"], before_data["f1_macro_pct"]] if before_data else None
    elif model_key == "vocab":
        labels = ["Rewrite Rate %", "Readability Improved %"]
        vals = [metrics["active_rewrite_rate_pct"], metrics["readability_improvement_rate_pct"]]
        b_vals = [before_data["active_rewrite_rate_pct"], before_data["readability_improvement_rate_pct"]] if before_data else None
    else:
        labels = ["Accuracy", "Macro F1", "Weighted F1"]
        vals = [metrics["accuracy_pct"], metrics["f1_macro_pct"], metrics["f1_weighted_pct"]]
        b_vals = [before_data["accuracy_pct"], before_data["f1_macro_pct"], before_data["f1_weighted_pct"]] if before_data else None

    x = np.arange(len(labels))
    if b_vals:
        w = 0.35
        b1 = axes[0].bar(x - w / 2, b_vals, width=w, label="Before Training (Base)", color="#94A3B8")
        b2 = axes[0].bar(x + w / 2, vals, width=w, label="After 6 Epochs (Fine-Tuned)", color="#7C3AED")
        axes[0].legend()
        for bar, v in list(zip(b1, b_vals)) + list(zip(b2, vals)):
            axes[0].text(bar.get_x() + bar.get_width() / 2, v + 1.5, f"{v:.1f}%", ha="center", fontsize=8.5, fontweight="bold")
    else:
        b1 = axes[0].bar(x, vals, width=0.5, color="#7C3AED")
        for bar, v in zip(b1, vals):
            axes[0].text(bar.get_x() + bar.get_width() / 2, v + 1.5, f"{v:.1f}%", ha="center", fontsize=9, fontweight="bold")

    axes[0].set_xticks(x)
    axes[0].set_xticklabels(labels)
    axes[0].set_ylim(0, 110)
    axes[0].set_ylabel("Score (%)")
    axes[0].set_title(f"{metrics['task']}\nUnseen Test Results (N={metrics['n_unseen_samples']})")

    # Right panel: Epoch curve OR per-class breakdown
    if epochs and (val_accs or val_losses):
        if val_accs:
            axes[1].plot(epochs, val_accs, marker="o", linewidth=2.5, color="#10B981", label="Val Accuracy (%)")
            axes[1].set_ylim(0, 105)
            axes[1].set_ylabel("Validation Accuracy (%)")
        else:
            axes[1].plot(epochs, val_losses, marker="o", linewidth=2.5, color="#F59E0B", label="Val Loss")
            axes[1].set_ylabel("Validation Loss")
        axes[1].set_xlabel("Epoch")
        axes[1].set_title(f"Training Curve Across {len(epochs)} Epochs")
        axes[1].grid(alpha=0.3)
        axes[1].legend()
    elif model_key == "emotion":
        cls_names = list(metrics["per_class_f1_pct"].keys())
        cls_vals = list(metrics["per_class_f1_pct"].values())
        bars = axes[1].barh(cls_names, cls_vals, color="#6366F1")
        axes[1].set_xlim(0, 110)
        axes[1].set_xlabel("Unseen F1 Score (%)")
        axes[1].set_title("Per-Emotion Unseen Test F1")
        for bar, v in zip(bars, cls_vals):
            axes[1].text(v + 1.5, bar.get_y() + bar.get_height() / 2, f"{v:.1f}%", va="center", fontsize=8.5, fontweight="bold")
    else:
        axes[1].axis("off")
        axes[1].text(0.5, 0.5, "Run training cell to plot\nEpoch 1-6 validation curve", ha="center", va="center", fontsize=11, color="#64748B")

    plt.tight_layout()
    out_png = os.path.join(folder, f"chart_{tag}.png")
    plt.savefig(out_png, dpi=180)
    plt.close(fig)
    print(f"📈 Saved separate chart: {out_png}", flush=True)


def save_single_model_results(model_key: str, metrics: Dict[str, Any], results_dir: str, tag: str, device_name: str):
    folder = os.path.join(results_dir, MODEL_FOLDER_MAP[model_key])
    os.makedirs(folder, exist_ok=True)

    # 1. JSON
    json_path = os.path.join(folder, f"unseen_{tag}.json")
    with open(json_path, "w", encoding="utf-8") as jf:
        json.dump({"device": device_name, **metrics}, jf, indent=2)

    # 2. CSV summary + sample predictions
    csv_path = os.path.join(folder, f"unseen_metrics_{tag}.csv")
    with open(csv_path, "w", newline="", encoding="utf-8") as cf:
        writer = csv.writer(cf)
        writer.writerow(["Metric", "Value"])
        for k, v in metrics.items():
            if not isinstance(v, (list, dict)):
                writer.writerow([k, v])

    samples_csv = os.path.join(folder, f"unseen_samples_{tag}.csv")
    rows = metrics.get("sample_misclassifications") or metrics.get("sample_outputs") or []
    if rows:
        with open(samples_csv, "w", newline="", encoding="utf-8") as sf:
            writer = csv.DictWriter(sf, fieldnames=list(rows[0].keys()))
            writer.writeheader()
            writer.writerows(rows)

    # 3. Markdown report
    md_path = os.path.join(folder, f"unseen_report_{tag}.md")
    with open(md_path, "w", encoding="utf-8") as mf:
        mf.write(f"## {metrics['task']} — Unseen Evaluation ({tag})\n\n")
        mf.write(f"- **Model:** `{metrics['model_evaluated']}`\n")
        mf.write(f"- **Unseen Dataset:** `{metrics['dataset']}` (`N={metrics['n_unseen_samples']}`)\n")
        mf.write(f"- **Device:** `{device_name}` | **Latency:** `{metrics['avg_latency_ms']} ms/sample`\n\n")
        if model_key == "safety":
            cm = metrics["confusion_matrix"]
            mf.write(f"| Accuracy | Precision | Recall | Macro F1 | TP / TN / FP / FN |\n| :---: | :---: | :---: | :---: | :---: |\n")
            mf.write(f"| **{metrics['accuracy_pct']}%** | {metrics['precision_pct']}% | {metrics['recall_pct']}% | **{metrics['f1_macro_pct']}%** | {cm['tp']} / {cm['tn']} / {cm['fp']} / {cm['fn']} |\n")
        elif model_key == "vocab":
            mf.write(f"| Active Rewrite Rate | Readability Improved | Avg Zipf Gain |\n| :---: | :---: | :---: |\n")
            mf.write(f"| **{metrics['active_rewrite_rate_pct']}%** | **{metrics['readability_improvement_rate_pct']}%** | `+{metrics['avg_zipf_frequency_gain']}` |\n")
        else:
            mf.write(f"| Accuracy | Macro F1 | Weighted F1 |\n| :---: | :---: | :---: |\n")
            mf.write(f"| **{metrics['accuracy_pct']}%** | **{metrics['f1_macro_pct']}%** | {metrics['f1_weighted_pct']}% |\n\n")
            mf.write("### Per-Class Emotion Unseen F1\n| Emotion | F1 Score |\n| :--- | :---: |\n")
            for k, v in metrics["per_class_f1_pct"].items():
                mf.write(f"| **{k}** | {v}% |\n")

    # 4. Separate PNG chart
    _plot_single_model_chart(model_key, metrics, folder, tag)
    print(f"📁 Saved all separate {model_key} unseen results in {folder}/", flush=True)


def main():
    parser = argparse.ArgumentParser(description="Evaluate StoryNest Models Separately on Unseen Online Test Splits")
    parser.add_argument(
        "--model",
        type=str,
        default="all",
        choices=["safety", "vocab", "emotion", "all"],
        help="Evaluate a single model (`safety`, `vocab`, `emotion`) or `all`",
    )
    parser.add_argument("--checkpoint-dir", type=str, default="./checkpoints", help="Directory containing fine-tuned checkpoints")
    parser.add_argument("--datasets-dir", type=str, default="./storynest_datasets", help="Directory storing local train/val/unseen_test CSVs")
    parser.add_argument("--results-dir", type=str, default="./stored_results", help="Directory to store separate per-model results")
    parser.add_argument("--test-samples", type=int, default=500, help="Number of unseen test split samples")
    parser.add_argument("--use-finetuned", action="store_true", help="Use fine-tuned checkpoint from --checkpoint-dir")
    args = parser.parse_args()

    os.makedirs(args.results_dir, exist_ok=True)
    device_id = 0 if torch.cuda.is_available() else -1
    device_name = torch.cuda.get_device_name(0) if torch.cuda.is_available() else "CPU"
    tag = "after_6epochs" if args.use_finetuned else "before_baseline"
    print(f"🔬 Unseen-Data Test | Model: {args.model.upper()} | Phase: {tag} | Device: {device_name}", flush=True)

    configs = {
        "safety": ("safety_roberta_model", "s-nlp/roberta_toxicity_classifier", evaluate_unseen_safety),
        "vocab": ("vocab_t5_simplifier_model", "mrm8488/t5-small-finetuned-text-simplification", evaluate_unseen_vocab),
        "emotion": ("emotion_distilbert_model", "bhadresh-savani/distilbert-base-uncased-emotion", evaluate_unseen_emotion),
    }
    selected = ["safety", "vocab", "emotion"] if args.model == "all" else [args.model]

    for key in selected:
        subfolder, hf_id, eval_fn = configs[key]
        model_path = resolve_model_path(args.checkpoint_dir, subfolder, hf_id, args.use_finetuned)
        metrics = eval_fn(model_path, args.datasets_dir, args.test_samples, device_id)
        save_single_model_results(key, metrics, args.results_dir, tag, device_name)


if __name__ == "__main__":
    main()
