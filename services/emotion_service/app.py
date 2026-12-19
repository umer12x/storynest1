import os
from fastapi import FastAPI
from pydantic import BaseModel
from transformers import pipeline

app = FastAPI(title="StoryNest Agent 5 — Pretrained Dialogue Emotion Classifier Container")

MODEL_ID = os.getenv("EMOTION_HF_MODEL", "bhadresh-savani/distilbert-base-uncased-emotion")
print(f"🎭 [Emotion Container] Loading pretrained model: {MODEL_ID}...", flush=True)
emo_pipe = pipeline("text-classification", model=MODEL_ID, device=-1)
print(f"✅ [Emotion Container] {MODEL_ID} ready on port 8003!", flush=True)


class EmotionRequest(BaseModel):
    text: str


@app.get("/health")
async def health():
    return {
        "status": "healthy",
        "container": "emotion-model-service",
        "model": MODEL_ID,
        "port": 8003,
    }


@app.post("/classify-emotion")
async def classify_emotion(req: EmotionRequest):
    text = (req.text or "").strip()
    if not text:
        return {"emotion": "neutral", "score": 1.0, "model": MODEL_ID}
    out = emo_pipe(text)[0]
    label = str(out.get("label", "neutral")).lower()
    score = float(out.get("score", 0.0))
    # Map love -> joy and low-confidence predictions -> neutral for storybook TTS prosody
    if label == "love":
        label = "joy"
    elif score < 0.55:
        label = "neutral"
    return {
        "emotion": label,
        "score": round(score, 4),
        "model": MODEL_ID,
    }
