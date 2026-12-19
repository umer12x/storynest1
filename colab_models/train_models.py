"""
StoryNest Multi-Model Training / Fine-Tuning Script (Colab & Kaggle GPU Ready)
=============================================================================
Supports training EACH specialist model SEPARATELY (`--model safety | vocab | emotion | all`)
with explicit Epoch + Step progress logging (`Epoch X/6 | Step Y/Z | Loss ...`) and separate
stored outputs under `./stored_results/<model_name>/`.

Datasets downloaded live online from Hugging Face Hub using ONLY `train` / `validation` splits
(strictly holding out `test` splits for `test_unseen_models.py` — zero data leakage):
  1. `safety`  -> `s-nlp/roberta_toxicity_classifier` on `SetFit/toxic_conversations_50k`
  2. `vocab`   -> `mrm8488/t5-small-finetuned-text-simplification` on `GEM/wiki_auto_asset_turk`
  3. `emotion` -> `bhadresh-savani/distilbert-base-uncased-emotion` on `dair-ai/emotion`

Usage examples:
  !python train_models.py --model safety  --epochs 6 --max-train-samples 3000
  !python train_models.py --model vocab   --epochs 6 --max-train-samples 3000
  !python train_models.py --model emotion --epochs 6 --max-train-samples 3000
"""

import argparse
import csv
import inspect
import json
import os
import time
from typing import Any, Dict, List

import numpy as np
import torch
from datasets import Dataset
from sklearn.metrics import accuracy_score, f1_score

from prepare_datasets import DATASET_SPECS, prepare_model_dataset
from transformers import (
    AutoModelForSeq2SeqLM,
    AutoModelForSequenceClassification,
    AutoTokenizer,
    DataCollatorForSeq2Seq,
    DataCollatorWithPadding,
    Seq2SeqTrainer,
    Seq2SeqTrainingArguments,
    Trainer,
    TrainerCallback,
    TrainingArguments,
)


MODEL_FOLDER_MAP = {
    "safety": "safety_roberta",
    "vocab": "vocab_t5_simplifier",
    "emotion": "emotion_distilbert",
}


def _eval_strategy_kwarg(cls=TrainingArguments, value: str = "epoch") -> Dict[str, str]:
    """Return `eval_strategy` on transformers >=4.41/v5 or `evaluation_strategy` on older versions."""
    params = inspect.signature(cls.__init__).parameters
    train_params = inspect.signature(TrainingArguments.__init__).parameters
    key = "eval_strategy" if ("eval_strategy" in params or "eval_strategy" in train_params) else "evaluation_strategy"
    return {key: value}


def _trainer_tokenizer_kwarg(cls, tokenizer) -> Dict[str, Any]:
    """Return `processing_class` on transformers >=4.46/v5 or `tokenizer` on older versions."""
    params = inspect.signature(cls.__init__).parameters
    trainer_params = inspect.signature(Trainer.__init__).parameters
    key = "processing_class" if ("processing_class" in params or "processing_class" in trainer_params) else "tokenizer"
    return {key: tokenizer}


class EpochStepLoggerCallback(TrainerCallback):
    """Prints clean, readable Epoch + Step training progress and end-of-epoch validation accuracy."""

    def __init__(self, model_name: str, total_epochs: int):
        self.model_name = model_name
        self.total_epochs = total_epochs

    def on_log(self, args, state, control, logs=None, **kwargs):
        if not logs or "loss" not in logs:
            return
        ep = logs.get("epoch", state.epoch or 0.0)
        loss = float(logs["loss"])
        lr = logs.get("learning_rate")
        lr_str = f" | LR: {lr:.2e}" if lr is not None else ""
        print(
            f"  [{self.model_name}] Epoch {ep:.2f}/{self.total_epochs} | "
            f"Step {state.global_step}/{state.max_steps} | Train Loss: {loss:.4f}{lr_str}",
            flush=True,
        )

    def on_evaluate(self, args, state, state_control=None, metrics=None, **kwargs):
        if not metrics:
            return
        ep = int(round(float(metrics.get("epoch", state.epoch or 0))))
        eval_loss = metrics.get("eval_loss")
        parts = [f"Epoch {ep}/{self.total_epochs} Done"]
        if eval_loss is not None:
            parts.append(f"Val Loss: {float(eval_loss):.4f}")
        if "eval_accuracy" in metrics:
            parts.append(f"Val Accuracy: {float(metrics['eval_accuracy']) * 100:.2f}%")
        if "eval_f1_macro" in metrics:
            parts.append(f"Val Macro F1: {float(metrics['eval_f1_macro']) * 100:.2f}%")
        print("=" * 72, flush=True)
        print(f"  ✅ [{self.model_name}] " + " | ".join(parts), flush=True)
        print("=" * 72, flush=True)


def _extract_epoch_history(model_label: str, log_history: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    rows = []
    for entry in log_history:
        if "eval_loss" in entry or "eval_accuracy" in entry:
            rows.append({
                "model": model_label,
                "epoch": round(float(entry.get("epoch", 0)), 2),
                "step": int(entry.get("step", 0)),
                "eval_loss": round(float(entry.get("eval_loss", 0.0)), 4),
                "eval_accuracy_pct": round(float(entry.get("eval_accuracy", 0.0)) * 100, 2) if "eval_accuracy" in entry else "",
                "eval_f1_macro_pct": round(float(entry.get("eval_f1_macro", 0.0)) * 100, 2) if "eval_f1_macro" in entry else "",
            })
    return rows


def _save_individual_training_results(model_key: str, model_result: Dict[str, Any], results_dir: str, epochs: int, device_name: str):
    folder = os.path.join(results_dir, MODEL_FOLDER_MAP[model_key])
    os.makedirs(folder, exist_ok=True)

    summary_file = os.path.join(folder, "training_summary.json")
    payload = {
        "model_key": model_key,
        "device": device_name,
        "epochs": epochs,
        **model_result,
    }
    with open(summary_file, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2)

    csv_file = os.path.join(folder, "epoch_training_history.csv")
    with open(csv_file, "w", newline="", encoding="utf-8") as cf:
        writer = csv.DictWriter(cf, fieldnames=["model", "epoch", "step", "eval_loss", "eval_accuracy_pct", "eval_f1_macro_pct"])
        writer.writeheader()
        for row in model_result.get("epoch_history", []):
            writer.writerow(row)

    print(f"📁 Stored {model_key} training logs in {folder}/ (training_summary.json & epoch_training_history.csv)", flush=True)


def compute_clf_metrics(eval_pred):
    logits, labels = eval_pred
    preds = np.argmax(logits, axis=-1)
    return {
        "accuracy": float(accuracy_score(labels, preds)),
        "f1_macro": float(f1_score(labels, preds, average="macro", zero_division=0)),
    }


def _load_project_csv_split(csv_path: str) -> Dataset:
    with open(csv_path, encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    return Dataset.from_list(rows)


def train_toxicity_safety_model(output_dir: str, datasets_dir: str, max_samples: int, epochs: int, batch_size: int) -> Dict[str, Any]:
    """
    Fine-tunes `s-nlp/roberta_toxicity_classifier` using project-local
    `./datasets/safety_roberta/train.csv` and `val.csv` (from `SetFit/toxic_conversations_50k`).
    """
    model_id = "s-nlp/roberta_toxicity_classifier"
    save_path = os.path.join(output_dir, "safety_roberta_model")
    info = prepare_model_dataset("safety", datasets_dir=datasets_dir, train_limit=max_samples)
    print(f"\n🛡️ [Safety RoBERTa] Loading training split from `{info['train_csv']}`...", flush=True)

    train_ds = _load_project_csv_split(info["train_csv"])
    val_ds = _load_project_csv_split(info["val_csv"])

    tokenizer = AutoTokenizer.from_pretrained(model_id)
    model = AutoModelForSequenceClassification.from_pretrained(model_id, num_labels=2)

    def preprocess(batch):
        enc = tokenizer(batch["text"], truncation=True, max_length=128)
        enc["labels"] = [int(lbl) for lbl in batch["label"]]
        return enc

    train_tok = train_ds.map(preprocess, batched=True, remove_columns=train_ds.column_names)
    val_tok = val_ds.map(preprocess, batched=True, remove_columns=val_ds.column_names)

    steps_per_epoch = max(1, len(train_tok) // batch_size)
    log_every = max(10, steps_per_epoch // 4)

    args = TrainingArguments(
        output_dir=save_path,
        num_train_epochs=epochs,
        per_device_train_batch_size=batch_size,
        per_device_eval_batch_size=batch_size,
        learning_rate=2e-5,
        weight_decay=0.01,
        save_strategy="epoch",
        load_best_model_at_end=True,
        metric_for_best_model="f1_macro",
        logging_strategy="steps",
        logging_steps=log_every,
        disable_tqdm=True,
        fp16=torch.cuda.is_available(),
        report_to="none",
        **_eval_strategy_kwarg(TrainingArguments, "epoch"),
    )

    trainer = Trainer(
        model=model,
        args=args,
        train_dataset=train_tok,
        eval_dataset=val_tok,
        data_collator=DataCollatorWithPadding(tokenizer=tokenizer),
        compute_metrics=compute_clf_metrics,
        callbacks=[EpochStepLoggerCallback("safety_roberta", epochs)],
        **_trainer_tokenizer_kwarg(Trainer, tokenizer),
    )

    t0 = time.time()
    trainer.train()
    val_metrics = trainer.evaluate()
    trainer.save_model(save_path)
    tokenizer.save_pretrained(save_path)

    return {
        "base_model": model_id,
        "dataset": f"{DATASET_SPECS['safety']['hf_dataset']} (train split)",
        "train_samples": len(train_tok),
        "val_samples": len(val_tok),
        "best_val_accuracy_pct": round(val_metrics.get("eval_accuracy", 0.0) * 100, 2),
        "best_val_f1_macro_pct": round(val_metrics.get("eval_f1_macro", 0.0) * 100, 2),
        "train_time_sec": round(time.time() - t0, 1),
        "saved_checkpoint": save_path,
        "epoch_history": _extract_epoch_history("safety_roberta", trainer.state.log_history),
    }


def train_vocab_simplifier_model(output_dir: str, datasets_dir: str, max_samples: int, epochs: int, batch_size: int) -> Dict[str, Any]:
    """
    Fine-tunes `mrm8488/t5-small-finetuned-text-simplification` using project-local
    `./datasets/vocab_t5_simplifier/train.csv` and `val.csv` (from `GEM/wiki_auto_asset_turk`).
    """
    model_id = "mrm8488/t5-small-finetuned-text-simplification"
    save_path = os.path.join(output_dir, "vocab_t5_simplifier_model")
    info = prepare_model_dataset("vocab", datasets_dir=datasets_dir, train_limit=max_samples)
    print(f"\n📖 [Vocab T5 Simplifier] Loading training split from `{info['train_csv']}`...", flush=True)

    train_ds = _load_project_csv_split(info["train_csv"])
    val_ds = _load_project_csv_split(info["val_csv"])
    src_col, tgt_col = "source", "target"

    tokenizer = AutoTokenizer.from_pretrained(model_id)
    model = AutoModelForSeq2SeqLM.from_pretrained(model_id)

    def preprocess_seq2seq(batch):
        inputs = [f"simplify: {s}" for s in batch[src_col]]
        targets = [
            (t[0] if isinstance(t, list) and len(t) > 0 else str(t))
            for t in batch[tgt_col]
        ]
        model_inputs = tokenizer(inputs, max_length=256, truncation=True)
        labels = tokenizer(text_target=targets, max_length=96, truncation=True)
        model_inputs["labels"] = labels["input_ids"]
        return model_inputs

    train_tok = train_ds.map(preprocess_seq2seq, batched=True, remove_columns=train_ds.column_names)
    val_tok = val_ds.map(preprocess_seq2seq, batched=True, remove_columns=val_ds.column_names)

    steps_per_epoch = max(1, len(train_tok) // batch_size)
    log_every = max(10, steps_per_epoch // 4)

    args = Seq2SeqTrainingArguments(
        output_dir=save_path,
        num_train_epochs=epochs,
        per_device_train_batch_size=batch_size,
        per_device_eval_batch_size=batch_size,
        learning_rate=3e-5,
        weight_decay=0.01,
        save_strategy="epoch",
        load_best_model_at_end=True,
        logging_strategy="steps",
        logging_steps=log_every,
        disable_tqdm=True,
        fp16=torch.cuda.is_available(),
        report_to="none",
        **_eval_strategy_kwarg(Seq2SeqTrainingArguments, "epoch"),
    )

    trainer = Seq2SeqTrainer(
        model=model,
        args=args,
        train_dataset=train_tok,
        eval_dataset=val_tok,
        data_collator=DataCollatorForSeq2Seq(tokenizer=tokenizer, model=model),
        callbacks=[EpochStepLoggerCallback("vocab_t5_simplifier", epochs)],
        **_trainer_tokenizer_kwarg(Seq2SeqTrainer, tokenizer),
    )

    t0 = time.time()
    trainer.train()
    val_metrics = trainer.evaluate()
    trainer.save_model(save_path)
    tokenizer.save_pretrained(save_path)

    return {
        "base_model": model_id,
        "dataset": f"{DATASET_SPECS['vocab']['hf_dataset']} (original -> simplified_age_5)",
        "train_samples": len(train_tok),
        "val_samples": len(val_tok),
        "best_val_loss": round(float(val_metrics.get("eval_loss", 0.0)), 4),
        "train_time_sec": round(time.time() - t0, 1),
        "saved_checkpoint": save_path,
        "epoch_history": _extract_epoch_history("vocab_t5_simplifier", trainer.state.log_history),
    }


def train_emotion_model(output_dir: str, datasets_dir: str, max_samples: int, epochs: int, batch_size: int) -> Dict[str, Any]:
    """
    Fine-tunes `bhadresh-savani/distilbert-base-uncased-emotion` using project-local
    `./datasets/emotion_distilbert/train.csv` and `val.csv` (from `dair-ai/emotion`).
    """
    model_id = "bhadresh-savani/distilbert-base-uncased-emotion"
    save_path = os.path.join(output_dir, "emotion_distilbert_model")
    info = prepare_model_dataset("emotion", datasets_dir=datasets_dir, train_limit=max_samples)
    print(f"\n🎭 [Emotion DistilBERT] Loading training split from `{info['train_csv']}`...", flush=True)

    train_ds = _load_project_csv_split(info["train_csv"])
    val_ds = _load_project_csv_split(info["val_csv"])

    tokenizer = AutoTokenizer.from_pretrained(model_id)
    model = AutoModelForSequenceClassification.from_pretrained(model_id)

    id_to_name = {0: "sadness", 1: "joy", 2: "love", 3: "anger", 4: "fear", 5: "surprise"}
    model_label2id = {k.lower(): int(v) for k, v in model.config.label2id.items()}

    def preprocess(batch):
        enc = tokenizer(batch["text"], truncation=True, max_length=256)
        enc["labels"] = [model_label2id.get(id_to_name.get(int(lbl), "joy"), int(lbl)) for lbl in batch["label"]]
        return enc

    train_tok = train_ds.map(preprocess, batched=True, remove_columns=train_ds.column_names)
    val_tok = val_ds.map(preprocess, batched=True, remove_columns=val_ds.column_names)

    steps_per_epoch = max(1, len(train_tok) // batch_size)
    log_every = max(10, steps_per_epoch // 4)

    args = TrainingArguments(
        output_dir=save_path,
        num_train_epochs=epochs,
        per_device_train_batch_size=batch_size,
        per_device_eval_batch_size=batch_size,
        learning_rate=2e-5,
        weight_decay=0.01,
        save_strategy="epoch",
        load_best_model_at_end=True,
        metric_for_best_model="f1_macro",
        logging_strategy="steps",
        logging_steps=log_every,
        disable_tqdm=True,
        fp16=torch.cuda.is_available(),
        report_to="none",
        **_eval_strategy_kwarg(TrainingArguments, "epoch"),
    )

    trainer = Trainer(
        model=model,
        args=args,
        train_dataset=train_tok,
        eval_dataset=val_tok,
        data_collator=DataCollatorWithPadding(tokenizer=tokenizer),
        compute_metrics=compute_clf_metrics,
        callbacks=[EpochStepLoggerCallback("emotion_distilbert", epochs)],
        **_trainer_tokenizer_kwarg(Trainer, tokenizer),
    )

    t0 = time.time()
    trainer.train()
    val_metrics = trainer.evaluate()
    trainer.save_model(save_path)
    tokenizer.save_pretrained(save_path)

    return {
        "base_model": model_id,
        "dataset": f"{DATASET_SPECS['emotion']['hf_dataset']} (story emotion split)",
        "train_samples": len(train_tok),
        "val_samples": len(val_tok),
        "best_val_accuracy_pct": round(val_metrics.get("eval_accuracy", 0.0) * 100, 2),
        "best_val_f1_macro_pct": round(val_metrics.get("eval_f1_macro", 0.0) * 100, 2),
        "train_time_sec": round(time.time() - t0, 1),
        "saved_checkpoint": save_path,
        "epoch_history": _extract_epoch_history("emotion_distilbert", trainer.state.log_history),
    }


def main():
    parser = argparse.ArgumentParser(description="Train StoryNest Models Separately or Together")
    parser.add_argument(
        "--model",
        type=str,
        default="all",
        choices=["safety", "vocab", "emotion", "all"],
        help="Train a specific model (`safety`, `vocab`, `emotion`) or `all`",
    )
    parser.add_argument("--output-dir", type=str, default="./checkpoints", help="Directory to save fine-tuned models")
    parser.add_argument("--datasets-dir", type=str, default="./storynest_datasets", help="Directory storing local train/val/unseen_test CSVs")
    parser.add_argument("--results-dir", type=str, default="./stored_results", help="Directory to store per-model results")
    parser.add_argument("--max-train-samples", type=int, default=3000, help="Max training samples per dataset")
    parser.add_argument("--epochs", type=int, default=6, help="Number of fine-tuning epochs")
    parser.add_argument("--batch-size", type=int, default=16, help="Training batch size")
    args = parser.parse_args()

    os.makedirs(args.output_dir, exist_ok=True)
    os.makedirs(args.results_dir, exist_ok=True)
    device_name = torch.cuda.get_device_name(0) if torch.cuda.is_available() else "CPU"
    print(f"🚀 StoryNest Fine-Tuning | Model: {args.model.upper()} | Epochs: {args.epochs} | Device: {device_name}", flush=True)

    runners = {
        "safety": train_toxicity_safety_model,
        "vocab": train_vocab_simplifier_model,
        "emotion": train_emotion_model,
    }
    selected = ["safety", "vocab", "emotion"] if args.model == "all" else [args.model]

    summary_path = os.path.join(args.results_dir, "all_models_training_summary.json")
    summary: Dict[str, Any] = {"device": device_name, "epochs": args.epochs, "models_trained": {}}
    if os.path.exists(summary_path):
        try:
            with open(summary_path, encoding="utf-8") as f:
                summary = json.load(f)
        except Exception:
            pass

    for key in selected:
        res = runners[key](args.output_dir, args.datasets_dir, args.max_train_samples, args.epochs, args.batch_size)
        _save_individual_training_results(key, res, args.results_dir, args.epochs, device_name)
        summary["models_trained"][MODEL_FOLDER_MAP[key]] = res

    with open(summary_path, "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)

    print(f"\n🎉 Training finished for: {', '.join(selected)}. Results stored in {args.results_dir}/", flush=True)


if __name__ == "__main__":
    main()
