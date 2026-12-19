import os
from fastapi import FastAPI
from pydantic import BaseModel
from transformers import pipeline

app = FastAPI(title="StoryNest Agent 0 — Pretrained Toxicity Model Container")

MODEL_ID = os.getenv("SAFETY_HF_MODEL", "s-nlp/roberta_toxicity_classifier")
print(f"🛡️ [Safety Container] Loading pretrained model: {MODEL_ID}...", flush=True)
tox_pipe = pipeline("text-classification", model=MODEL_ID, device=-1)
print(f"✅ [Safety Container] {MODEL_ID} ready on port 8001!", flush=True)


class SafetyRequest(BaseModel):
    text: str
    threshold: float = 0.60


@app.get("/health")
async def health():
    return {
        "status": "healthy",
        "container": "safety-model-service",
        "model": MODEL_ID,
        "port": 8001,
    }


@app.post("/predict")
async def predict_toxicity(req: SafetyRequest):
    text = (req.text or "").strip()
    if not text:
        return {"toxic": False, "label": "neutral", "score": 0.0, "model": MODEL_ID}
    out = tox_pipe(text)[0]
    label = str(out.get("label", "")).lower()
    score = float(out.get("score", 0.0))
    is_toxic = label in ("toxic", "label_1", "1") and score >= req.threshold
    return {
        "toxic": is_toxic,
        "label": label,
        "score": round(score, 4),
        "model": MODEL_ID,
    }
