import os
import re
from typing import List, Dict, Optional
from fastapi import FastAPI
from pydantic import BaseModel
from transformers import pipeline
from wordfreq import zipf_frequency

app = FastAPI(title="StoryNest Agent 4 — Pretrained Vocabulary Scanner & T5 Simplifier Container")

MODEL_ID = os.getenv("SIMPLIFIER_HF_MODEL", "mrm8488/t5-small-finetuned-text-simplification")
print(f"📚 [Vocab Simplifier Container] Loading pretrained model: {MODEL_ID}...", flush=True)
t5_pipe = pipeline("text2text-generation", model=MODEL_ID, device=-1)
print(f"✅ [Vocab Simplifier Container] {MODEL_ID} + wordfreq ready on port 8002!", flush=True)

_CHILD_FAMILIAR_WORDS = {
    "butterfly", "butterflies", "strawberry", "strawberries", "blueberry", "blueberries",
    "elephant", "elephants", "dinosaur", "dinosaurs", "rainbow", "rainbows", "sunshine",
    "grandmother", "grandfather", "waterslide", "caterpillar", "caterpillars", "whispered",
    "whispering", "giggled", "giggling", "sparkling", "sparkled", "twinkling", "mushroom",
    "mushrooms", "firefly", "fireflies", "snowflake", "snowflakes", "marshmallow",
    "marshmallows", "cupcake", "cupcakes", "pancake", "pancakes", "penguin", "penguins",
    "squirrel", "squirrels", "hedgehog", "dragon", "dragons", "unicorn", "unicorns",
    "princess", "castle", "lantern", "treasure", "adventure", "together", "favorite",
    "beautiful", "wonderful", "birthday", "bedroom", "blanket", "chocolate", "cinnamon",
    "cheered", "gasped", "beamed", "sighed", "panted", "exclaimed", "replied", "laughed",
    "shouted", "joyfully", "joyful", "fearfully", "warmly", "gently", "sadly", "excitedly",
    "happily", "kindly", "carefully", "mossy", "twisty", "golden", "crystal", "pathway",
    "pathways", "hilltop", "waterfall", "crossroads", "delight", "glowing", "shining",
    "secret", "crossed", "underground", "strange", "worry", "dangerous", "brave", "started",
    "amazing", "curious", "gleaming", "stretched", "direction", "rescue", "bush", "bushes",
}

_LEXICAL_MAP: Dict[str, str] = {
    "luminescent": "glowing",
    "perilous": "dangerous",
    "subterranean": "underground",
    "benevolent": "kind",
    "voracious": "hungry",
    "commenced": "started",
    "traversed": "crossed",
    "elated": "very happy",
    "resided": "lived",
    "gargantuan": "huge",
    "inquisitive": "curious",
    "velocity": "speed",
    "trepidation": "worry",
    "melancholy": "sad",
    "cacophony": "loud noise",
    "ephemeral": "short",
    "labyrinthine": "twisty",
    "resplendent": "shining",
    "clandestine": "secret",
    "formidable": "tough",
    "arduous": "hard",
    "illuminated": "lit up",
    "illuminating": "lighting up",
    "magnificent": "amazing",
    "astonishing": "surprising",
    "courageous": "brave",
    "descended": "went down",
    "ascended": "climbed up",
    "exhausted": "very tired",
    "peculiar": "strange",
    "tranquil": "calm",
    "ancient": "very old",
    "shimmering": "shining",
    "radiant": "bright",
}


class VocabScanRequest(BaseModel):
    text: str
    child_age: int = 6
    character_names: Optional[List[str]] = None


class SentenceSimplifyRequest(BaseModel):
    sentence: str


@app.get("/health")
async def health():
    return {
        "status": "healthy",
        "container": "vocab-simplifier-service",
        "scanner_model": "wordfreq-zipf-lexile",
        "simplifier_model": MODEL_ID,
        "port": 8002,
    }


_T5_WORD_CACHE: Dict[str, Optional[str]] = {}


@app.post("/scan-and-simplify")
async def scan_and_simplify(req: VocabScanRequest):
    if req.child_age <= 5:
        zipf_cutoff = 3.75
    elif req.child_age <= 8:
        zipf_cutoff = 3.45
    else:
        zipf_cutoff = 3.10

    ignore_names = {tok.lower() for n in (req.character_names or []) for tok in n.split()}
    tokens = re.findall(r"\b[A-Za-z]{5,}\b", req.text or "")
    seen = set()
    flagged: List[Dict[str, str]] = []
    t5_calls = 0
    max_t5_calls = 4

    for raw_tok in tokens:
        low = raw_tok.lower()
        if low in seen or low in _CHILD_FAMILIAR_WORDS or low in ignore_names:
            continue
        seen.add(low)

        zf = zipf_frequency(low, "en")
        if low in _LEXICAL_MAP or (0.0 < zf < zipf_cutoff):
            simpler = _LEXICAL_MAP.get(low)
            if not simpler and low in _T5_WORD_CACHE:
                simpler = _T5_WORD_CACHE[low]
            if not simpler and low not in _T5_WORD_CACHE and t5_calls < max_t5_calls:
                t5_calls += 1
                try:
                    out = t5_pipe(f"simplify: The {low} thing.", max_new_tokens=16)[0]["generated_text"]
                    cand_words = [
                        w.lower() for w in re.findall(r"\b[A-Za-z]{3,}\b", out)
                        if w.lower() not in ("the", "thing", "simplify", low)
                    ]
                    if cand_words and zipf_frequency(cand_words[0], "en") > zf + 0.4:
                        simpler = cand_words[0]
                except Exception:
                    pass
                _T5_WORD_CACHE[low] = simpler
            if simpler and simpler.lower() != low:
                flagged.append({
                    "original": raw_tok,
                    "replacement": simpler,
                    "reason": f"Zipf={zf:.2f} (<{zipf_cutoff} for age {req.child_age}) • Simplified by {MODEL_ID}",
                })

    return {
        "flagged_words": flagged,
        "is_clean": len(flagged) == 0,
        "model": MODEL_ID,
    }


@app.post("/simplify-sentence")
async def simplify_sentence(req: SentenceSimplifyRequest):
    out = t5_pipe(f"simplify: {req.sentence}", max_new_tokens=48)[0]["generated_text"].strip()
    return {
        "original": req.sentence,
        "simplified": out,
        "model": MODEL_ID,
    }
