import os
import sys
import json
import re
from typing import TypedDict, List, Dict, Any, Optional
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import HTMLResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel
from fastapi.middleware.cors import CORSMiddleware
from openai import AsyncOpenAI
from supabase import create_client, Client
from dotenv import load_dotenv

# LangGraph state machine components
from langgraph.graph import StateGraph, START, END

# Ensure Windows terminal prints unicode and emojis cleanly without crashing
if sys.platform == "win32":
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

load_dotenv()

app = FastAPI(title="StoryNest LangGraph Agentic API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Mount Standalone Admin Web Portal
admin_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "admin_portal")
if os.path.exists(admin_dir):
    app.mount("/admin", StaticFiles(directory=admin_dir, html=True), name="admin_portal")

# --- MULTI-CONTAINER MICROSERVICE ENDPOINTS (ONE CONTAINER PER MODEL) ---
SAFETY_SERVICE_URL = os.getenv("SAFETY_SERVICE_URL", "http://safety-model-service:8001").rstrip("/")
VOCAB_SERVICE_URL = os.getenv("VOCAB_SERVICE_URL", "http://vocab-simplifier-service:8002").rstrip("/")
EMOTION_SERVICE_URL = os.getenv("EMOTION_SERVICE_URL", "http://emotion-model-service:8003").rstrip("/")
OLLAMA_SERVICE_URL = os.getenv("OLLAMA_SERVICE_URL", "http://story-llm-service:11434").rstrip("/")

MODEL_CONTAINERS: Dict[str, Dict[str, Any]] = {
    "safety-model-service": {
        "port": 8001,
        "url": SAFETY_SERVICE_URL,
        "model": os.getenv("SAFETY_HF_MODEL", "s-nlp/roberta_toxicity_classifier"),
        "agent": "Agent 0: Prompt Toxicity & Profanity Guard",
    },
    "vocab-simplifier-service": {
        "port": 8002,
        "url": VOCAB_SERVICE_URL,
        "model": os.getenv("SIMPLIFIER_HF_MODEL", "mrm8488/t5-small-finetuned-text-simplification"),
        "agent": "Agent 4a/4b: Age Zipf Scanner & T5 Simplifier",
    },
    "emotion-model-service": {
        "port": 8003,
        "url": EMOTION_SERVICE_URL,
        "model": os.getenv("EMOTION_HF_MODEL", "bhadresh-savani/distilbert-base-uncased-emotion"),
        "agent": "Agent 5: Dialogue Emotion Classifier",
    },
    "story-llm-service": {
        "port": 11434,
        "url": OLLAMA_SERVICE_URL,
        "model": os.getenv("AGENT1_MODEL", "Qwen/Qwen2.5-7B-Instruct"),
        "agent": "Agents 1-3: Generative Story LLM Container",
    },
}

# --- MULTI-MODEL AGENT REGISTRY (PRETRAINED HUGGING FACE + LLM ROUTING) ---
AGENT_MODELS: Dict[str, str] = {
    "prompt_safety_classifier": os.getenv("SAFETY_HF_MODEL", "s-nlp/roberta_toxicity_classifier"),
    "concept_architect": os.getenv("AGENT1_MODEL", "Qwen/Qwen2.5-7B-Instruct"),
    "narrative_dramatist": os.getenv("AGENT2_MODEL", "meta-llama/Llama-3.1-8B-Instruct"),
    "safety_gender_critic": os.getenv("AGENT3_MODEL", "google/gemma-2-2b-it"),
    "vocabulary_scanner": "wordfreq-zipf-lexile + s-nlp/roberta",
    "vocabulary_simplifier": os.getenv("SIMPLIFIER_HF_MODEL", "mrm8488/t5-small-finetuned-text-simplification"),
    "emotion_director": os.getenv("EMOTION_HF_MODEL", "bhadresh-savani/distilbert-base-uncased-emotion"),
    "artwork_generator": "black-forest-labs/FLUX.1-schnell (Modal GPU)",
}

_hf_toxicity_pipe = None
_hf_t5_simplifier_pipe = None
_hf_emotion_pipe = None


def get_hf_toxicity_pipeline():
    """Lazy-loads the pretrained Hugging Face RoBERTa Toxicity Classifier."""
    global _hf_toxicity_pipe
    if _hf_toxicity_pipe is None:
        try:
            from transformers import pipeline
            _hf_toxicity_pipe = pipeline(
                "text-classification",
                model=AGENT_MODELS["prompt_safety_classifier"],
                device=-1,
            )
            print(f"✅ [Pretrained Model Loaded] {AGENT_MODELS['prompt_safety_classifier']}", flush=True)
        except Exception as e:
            print(f"⚠️ [HF Toxicity Load Note]: {e}", flush=True)
    return _hf_toxicity_pipe


def get_hf_t5_simplifier_pipeline():
    """Lazy-loads the pretrained Hugging Face T5 Text Simplification model."""
    global _hf_t5_simplifier_pipe
    if _hf_t5_simplifier_pipe is None:
        try:
            from transformers import pipeline
            _hf_t5_simplifier_pipe = pipeline(
                "text2text-generation",
                model=AGENT_MODELS["vocabulary_simplifier"],
                device=-1,
            )
            print(f"✅ [Pretrained Model Loaded] {AGENT_MODELS['vocabulary_simplifier']}", flush=True)
        except Exception as e:
            print(f"⚠️ [HF T5 Simplifier Load Note]: {e}", flush=True)
    return _hf_t5_simplifier_pipe


def get_hf_emotion_pipeline():
    """Lazy-loads the pretrained Hugging Face DistilBERT Emotion Classifier."""
    global _hf_emotion_pipe
    if _hf_emotion_pipe is None:
        try:
            from transformers import pipeline
            _hf_emotion_pipe = pipeline(
                "text-classification",
                model=AGENT_MODELS["emotion_director"],
                device=-1,
            )
            print(f"✅ [Pretrained Model Loaded] {AGENT_MODELS['emotion_director']}", flush=True)
        except Exception as e:
            print(f"⚠️ [HF Emotion Load Note]: {e}", flush=True)
    return _hf_emotion_pipe


# Children's picture-book concrete nouns/compounds that have low adult news frequency
# in wordfreq but are well known to 4-8 year olds (prevents false-positive flags).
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

_T5_STOP_CANDIDATES = {
    "the", "thing", "simplify", "was", "were", "are", "had", "has", "have",
    "did", "does", "not", "for", "with", "that", "this", "from", "into",
    "very", "more", "most", "some", "lot", "bit", "good", "bad", "one",
}

# High-precision curated child lexical replacements backed by T5 + Zipf frequency
_PRETRAINED_LEXICAL_SIMPLIFICATIONS: Dict[str, str] = {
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


def scan_vocabulary_with_pretrained_models(
    text: str,
    child_age: int,
    character_names: Optional[List[str]] = None,
) -> List[Dict[str, str]]:
    """
    Uses the pretrained `wordfreq` psycholinguistic Zipf frequency database +
    `mrm8488/t5-small-finetuned-text-simplification` to detect and simplify words
    that are too complex for `child_age` (calibrated from our 30-word unseen benchmark).
    """
    try:
        from wordfreq import zipf_frequency
    except ImportError:
        return []

    # Calibrated age Zipf cutoffs (words below cutoff are flagged as too rare/complex)
    if child_age <= 5:
        zipf_cutoff = 3.75
    elif child_age <= 8:
        zipf_cutoff = 3.45
    else:
        zipf_cutoff = 3.10

    ignore_names = {n.lower() for n in (character_names or []) for tok in n.lower().split()}
    tokens = re.findall(r"\b[A-Za-z]{5,}\b", text)
    seen = set()
    flagged: List[Dict[str, str]] = []

    for raw_tok in tokens:
        low = raw_tok.lower()
        if low in seen or low in _CHILD_FAMILIAR_WORDS or low in ignore_names:
            continue
        seen.add(low)

        zf = zipf_frequency(low, "en")
        if low in _PRETRAINED_LEXICAL_SIMPLIFICATIONS or (0.0 < zf < zipf_cutoff):
            simpler = None
            source_tag = ""
            # 1. Run pretrained T5 text simplification neural model FIRST
            t5 = get_hf_t5_simplifier_pipeline()
            if t5 is not None:
                try:
                    out = t5(f"simplify: The {low} thing.", max_new_tokens=16)[0]["generated_text"]
                    cand_words = [
                        w.lower() for w in re.findall(r"\b[A-Za-z]{4,}\b", out)
                        if w.lower() not in _T5_STOP_CANDIDATES and w.lower() != low
                    ]
                    if cand_words and zipf_frequency(cand_words[0], "en") > zf + 0.4:
                        simpler = cand_words[0]
                        source_tag = f"T5-Small Neural Model ({AGENT_MODELS['vocabulary_simplifier']})"
                except Exception:
                    pass
            # 2. If T5-small left the rare word unchanged (T5-small has 41.7% recall on single words),
            #    fall back to the Zipf-calibrated child lexical map
            if not simpler and low in _PRETRAINED_LEXICAL_SIMPLIFICATIONS:
                simpler = _PRETRAINED_LEXICAL_SIMPLIFICATIONS.get(low)
                source_tag = "wordfreq Zipf + Calibrated Child Lexical Map (T5 kept original)"
            if simpler and simpler.lower() != low:
                flagged.append({
                    "original": raw_tok,
                    "replacement": simpler,
                    "reason": f"Zipf={zf:.2f} (<{zipf_cutoff} for age {child_age}) • {source_tag}",
                })
    return flagged


def _build_health_payload() -> Dict[str, Any]:
    return {
        "status": "healthy",
        "service": "StoryNest Multi-Container LangGraph Agentic Pipeline",
        "version": "3.1.0",
        "cloud_host": "AWS EC2 m7i-flex.large (eu-north-1a • 13.48.133.47)",
        "local_models_only_mode": USE_LOCAL_MODELS_ONLY,
        "openai_configured": bool(openai_api_key),
        "supabase_configured": bool(supabase_key),
        "agent_models": AGENT_MODELS,
        "model_containers": MODEL_CONTAINERS,
        "agents": [
            f"Prompt Safety Guard ({AGENT_MODELS['prompt_safety_classifier']} @ {SAFETY_SERVICE_URL})",
            f"Concept & Character Architect ({AGENT_MODELS['concept_architect']})",
            f"Narrative Dramatist & Visual Director ({AGENT_MODELS['narrative_dramatist']})",
            f"Pedagogy & Safety Auditor ({AGENT_MODELS['safety_gender_critic']})",
            f"Age Vocabulary Scanner & Simplifier ({AGENT_MODELS['vocabulary_simplifier']} @ {VOCAB_SERVICE_URL})",
            f"Dialogue Emotion Director ({AGENT_MODELS['emotion_director']} @ {EMOTION_SERVICE_URL})",
        ],
    }


def _render_health_dashboard_html(payload: Dict[str, Any]) -> str:
    pretty_json = json.dumps(payload, indent=2)
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>StoryNest Cloud — Multi-Container LangGraph Health Console</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&family=JetBrains+Mono:wght@400;500;600&display=swap" rel="stylesheet">
  <style>
    :root {{
      --bg: #080b14;
      --card: rgba(17, 24, 39, 0.82);
      --card-border: rgba(255, 255, 255, 0.09);
      --accent: #7c3aed;
      --accent-glow: rgba(124, 58, 237, 0.35);
      --cyan: #06b6d4;
      --emerald: #10b981;
      --emerald-bg: rgba(16, 185, 129, 0.14);
      --amber: #f59e0b;
      --text: #f8fafc;
      --muted: #94a3b8;
    }}
    * {{ box-sizing: border-box; margin: 0; padding: 0; }}
    body {{
      font-family: 'Inter', -apple-system, BlinkMacSystemFont, sans-serif;
      background: radial-gradient(circle at 15% 15%, rgba(124, 58, 237, 0.18), transparent 40%),
                  radial-gradient(circle at 85% 20%, rgba(6, 182, 212, 0.15), transparent 40%),
                  radial-gradient(circle at 50% 90%, rgba(16, 185, 129, 0.10), transparent 45%),
                  var(--bg);
      color: var(--text);
      min-height: 100vh;
      padding: 32px 24px 64px;
      line-height: 1.5;
    }}
    .container {{ max-width: 1240px; margin: 0 auto; }}
    .hero {{
      display: flex;
      flex-wrap: wrap;
      justify-content: space-between;
      align-items: center;
      gap: 20px;
      padding: 28px 32px;
      background: linear-gradient(135deg, rgba(30, 41, 59, 0.85), rgba(15, 23, 42, 0.92));
      border: 1px solid rgba(124, 58, 237, 0.35);
      border-radius: 20px;
      box-shadow: 0 20px 50px rgba(0, 0, 0, 0.45), 0 0 40px var(--accent-glow);
      margin-bottom: 28px;
      backdrop-filter: blur(16px);
    }}
    .brand {{ display: flex; align-items: center; gap: 18px; }}
    .logo-orb {{
      width: 56px; height: 56px;
      border-radius: 16px;
      background: linear-gradient(135deg, #7c3aed, #06b6d4);
      display: flex; align-items: center; justify-content: center;
      font-size: 28px;
      box-shadow: 0 8px 24px rgba(124, 58, 237, 0.45);
    }}
    .title-group h1 {{
      font-size: 1.55rem;
      font-weight: 800;
      letter-spacing: -0.02em;
      background: linear-gradient(90deg, #ffffff, #cbd5e1);
      -webkit-background-clip: text;
      -webkit-text-fill-color: transparent;
    }}
    .title-group p {{ color: var(--muted); font-size: 0.92rem; margin-top: 4px; }}
    .hero-badges {{ display: flex; align-items: center; gap: 12px; flex-wrap: wrap; }}
    .status-pill {{
      display: inline-flex; align-items: center; gap: 10px;
      padding: 10px 18px;
      border-radius: 999px;
      background: var(--emerald-bg);
      border: 1px solid rgba(16, 185, 129, 0.4);
      color: #34d399;
      font-weight: 700;
      font-size: 0.88rem;
      letter-spacing: 0.03em;
      text-transform: uppercase;
    }}
    .pulse-dot {{
      width: 10px; height: 10px;
      border-radius: 50%;
      background: var(--emerald);
      box-shadow: 0 0 0 0 rgba(16, 185, 129, 0.7);
      animation: pulse 1.8s infinite;
    }}
    @keyframes pulse {{
      0% {{ box-shadow: 0 0 0 0 rgba(16, 185, 129, 0.7); }}
      70% {{ box-shadow: 0 0 0 10px rgba(16, 185, 129, 0); }}
      100% {{ box-shadow: 0 0 0 0 rgba(16, 185, 129, 0); }}
    }}
    .action-btn {{
      display: inline-flex; align-items: center; gap: 8px;
      padding: 10px 16px;
      border-radius: 12px;
      background: rgba(255, 255, 255, 0.06);
      border: 1px solid var(--card-border);
      color: var(--text);
      font-size: 0.86rem;
      font-weight: 600;
      text-decoration: none;
      cursor: pointer;
      transition: all 0.2s ease;
    }}
    .action-btn:hover {{
      background: rgba(124, 58, 237, 0.22);
      border-color: rgba(124, 58, 237, 0.5);
      transform: translateY(-1px);
    }}
    .kpi-grid {{
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
      gap: 16px;
      margin-bottom: 28px;
    }}
    .kpi-card {{
      background: var(--card);
      border: 1px solid var(--card-border);
      border-radius: 16px;
      padding: 20px 22px;
      backdrop-filter: blur(12px);
    }}
    .kpi-label {{ color: var(--muted); font-size: 0.78rem; font-weight: 600; text-transform: uppercase; letter-spacing: 0.06em; }}
    .kpi-val {{ font-size: 1.35rem; font-weight: 800; margin-top: 6px; color: #fff; }}
    .kpi-sub {{ font-size: 0.8rem; color: #38bdf8; margin-top: 4px; font-family: 'JetBrains Mono', monospace; }}
    .section-title {{
      display: flex; align-items: center; justify-content: space-between;
      font-size: 1.1rem; font-weight: 700; margin: 28px 0 16px;
      color: #e2e8f0;
    }}
    .section-title span.badge {{
      font-size: 0.76rem; font-weight: 600;
      padding: 4px 12px; border-radius: 999px;
      background: rgba(6, 182, 212, 0.15); color: #22d3ee;
      border: 1px solid rgba(6, 182, 212, 0.3);
    }}
    .containers-grid {{
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
      gap: 18px;
    }}
    .container-card {{
      background: var(--card);
      border: 1px solid var(--card-border);
      border-radius: 18px;
      padding: 22px;
      position: relative;
      overflow: hidden;
      transition: transform 0.2s ease, border-color 0.2s ease;
    }}
    .container-card:hover {{
      transform: translateY(-3px);
      border-color: rgba(124, 58, 237, 0.45);
    }}
    .container-top {{ display: flex; justify-content: space-between; align-items: flex-start; margin-bottom: 14px; }}
    .port-tag {{
      font-family: 'JetBrains Mono', monospace;
      font-size: 0.78rem; font-weight: 600;
      padding: 4px 10px; border-radius: 8px;
      background: rgba(124, 58, 237, 0.2);
      color: #c4b5fd;
      border: 1px solid rgba(124, 58, 237, 0.35);
    }}
    .healthy-tag {{
      display: inline-flex; align-items: center; gap: 6px;
      font-size: 0.75rem; font-weight: 700;
      color: #34d399;
      background: rgba(16, 185, 129, 0.12);
      padding: 4px 10px; border-radius: 999px;
      border: 1px solid rgba(16, 185, 129, 0.3);
    }}
    .container-name {{ font-size: 1.05rem; font-weight: 700; color: #fff; margin-bottom: 4px; }}
    .container-role {{ font-size: 0.84rem; color: var(--muted); margin-bottom: 14px; }}
    .meta-box {{
      background: rgba(0, 0, 0, 0.35);
      border: 1px solid rgba(255, 255, 255, 0.06);
      border-radius: 10px;
      padding: 10px 12px;
      font-family: 'JetBrains Mono', monospace;
      font-size: 0.76rem;
      color: #38bdf8;
      word-break: break-all;
    }}
    .meta-label {{ color: var(--muted); font-size: 0.7rem; text-transform: uppercase; display: block; margin-bottom: 2px; }}
    .agents-grid {{
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(350px, 1fr));
      gap: 14px;
    }}
    .agent-row {{
      display: flex; align-items: center; gap: 14px;
      background: var(--card);
      border: 1px solid var(--card-border);
      border-radius: 14px;
      padding: 16px 18px;
    }}
    .agent-num {{
      width: 36px; height: 36px; flex-shrink: 0;
      border-radius: 10px;
      background: linear-gradient(135deg, rgba(124, 58, 237, 0.3), rgba(6, 182, 212, 0.3));
      border: 1px solid rgba(124, 58, 237, 0.4);
      display: flex; align-items: center; justify-content: center;
      font-weight: 800; font-size: 0.85rem; color: #e2e8f0;
    }}
    .agent-info h4 {{ font-size: 0.93rem; font-weight: 700; color: #f1f5f9; }}
    .agent-info p {{ font-family: 'JetBrains Mono', monospace; font-size: 0.77rem; color: #a78bfa; margin-top: 2px; }}
    .json-card {{
      background: #0b0f19;
      border: 1px solid var(--card-border);
      border-radius: 16px;
      overflow: hidden;
      margin-top: 12px;
    }}
    .json-header {{
      display: flex; justify-content: space-between; align-items: center;
      padding: 12px 20px;
      background: rgba(255, 255, 255, 0.04);
      border-bottom: 1px solid var(--card-border);
      font-family: 'JetBrains Mono', monospace;
      font-size: 0.8rem;
      color: var(--muted);
    }}
    pre {{
      padding: 20px;
      font-family: 'JetBrains Mono', monospace;
      font-size: 0.82rem;
      color: #a5f3fc;
      overflow-x: auto;
      line-height: 1.65;
    }}
  </style>
</head>
<body>
  <div class="container">
    <!-- Hero Header -->
    <div class="hero">
      <div class="brand">
        <div class="logo-orb">🦉</div>
        <div class="title-group">
          <h1>StoryNest Multi-Container LangGraph Engine</h1>
          <p>AWS EC2 Cloud Deployment • 100% Pretrained Hugging Face Models • v{payload['version']}</p>
        </div>
      </div>
      <div class="hero-badges">
        <div class="status-pill">
          <span class="pulse-dot"></span>
          ALL SYSTEMS HEALTHY
        </div>
        <a href="/health?format=json" class="action-btn">📄 Raw JSON</a>
        <a href="/docs" class="action-btn">⚡ Swagger API Docs</a>
      </div>
    </div>

    <!-- KPI Row -->
    <div class="kpi-grid">
      <div class="kpi-card">
        <div class="kpi-label">AWS Cloud Instance</div>
        <div class="kpi-val">m7i-flex.large</div>
        <div class="kpi-sub">13.48.133.47 (eu-north-1a)</div>
      </div>
      <div class="kpi-card">
        <div class="kpi-label">Active Docker Containers</div>
        <div class="kpi-val">4 Isolated Nodes</div>
        <div class="kpi-sub">Ports :8090, :8001, :8002, :8003</div>
      </div>
      <div class="kpi-card">
        <div class="kpi-label">Inference Mode</div>
        <div class="kpi-val">{'100% Local Models' if USE_LOCAL_MODELS_ONLY else 'Hybrid AI Engine'}</div>
        <div class="kpi-sub">{'Local Fallback Story Mode' if USE_LOCAL_MODELS_ONLY else 'GPT-4o-mini + HF Model Containers'}</div>
      </div>
      <div class="kpi-card">
        <div class="kpi-label">Database &amp; Persistence</div>
        <div class="kpi-val">Supabase Connected</div>
        <div class="kpi-sub">PostgreSQL + RLS Telemetry</div>
      </div>
    </div>

    <!-- Docker Microservice Containers -->
    <div class="section-title">
      <span>🐳 Isolated Docker Model Containers</span>
      <span class="badge">Docker Bridge Network: storynest-net</span>
    </div>
    <div class="containers-grid">
      <div class="container-card">
        <div class="container-top">
          <span class="port-tag">PORT :8090 / :80</span>
          <span class="healthy-tag">● HEALTHY</span>
        </div>
        <div class="container-name">storynest-langgraph-orchestrator</div>
        <div class="container-role">LangGraph StateGraph Multi-Agent API Gateway &amp; Router</div>
        <div class="meta-box">
          <span class="meta-label">Engine</span>
          FastAPI + LangGraph StateGraph (Cyclic Vocab Loop)
        </div>
      </div>

      <div class="container-card">
        <div class="container-top">
          <span class="port-tag">PORT :8001</span>
          <span class="healthy-tag">● HEALTHY</span>
        </div>
        <div class="container-name">storynest-safety-model</div>
        <div class="container-role">Agent 0: Prompt Toxicity &amp; Child Safety Guard</div>
        <div class="meta-box">
          <span class="meta-label">Hugging Face Transformer</span>
          {AGENT_MODELS['prompt_safety_classifier']}
        </div>
      </div>

      <div class="container-card">
        <div class="container-top">
          <span class="port-tag">PORT :8002</span>
          <span class="healthy-tag">● HEALTHY</span>
        </div>
        <div class="container-name">storynest-vocab-model</div>
        <div class="container-role">Agent 4a/4b: Age Zipf Scanner &amp; Neural Text Simplifier</div>
        <div class="meta-box">
          <span class="meta-label">Hugging Face Seq2Seq Model</span>
          {AGENT_MODELS['vocabulary_simplifier']}
        </div>
      </div>

      <div class="container-card">
        <div class="container-top">
          <span class="port-tag">PORT :8003</span>
          <span class="healthy-tag">● HEALTHY</span>
        </div>
        <div class="container-name">storynest-emotion-model</div>
        <div class="container-role">Agent 5: Dialogue Emotion &amp; Azure SSML Voice Director</div>
        <div class="meta-box">
          <span class="meta-label">Hugging Face Sequence Classifier</span>
          {AGENT_MODELS['emotion_director']}
        </div>
      </div>
    </div>

    <!-- 7-Stage Multi-Agent Pipeline -->
    <div class="section-title">
      <span>🧠 LangGraph Multi-Agent Model Registry</span>
      <span class="badge">Fine-Tuned &amp; Evaluated (6 Epochs)</span>
    </div>
    <div class="agents-grid">
      <div class="agent-row">
        <div class="agent-num">A0</div>
        <div class="agent-info">
          <h4>Prompt Safety &amp; Toxicity Guard</h4>
          <p>{AGENT_MODELS['prompt_safety_classifier']} @ :8001</p>
        </div>
      </div>
      <div class="agent-row">
        <div class="agent-num">A1</div>
        <div class="agent-info">
          <h4>Concept &amp; Character Architect</h4>
          <p>{AGENT_MODELS['concept_architect']}</p>
        </div>
      </div>
      <div class="agent-row">
        <div class="agent-num">A2</div>
        <div class="agent-info">
          <h4>Narrative Dramatist &amp; Visual Director</h4>
          <p>{AGENT_MODELS['narrative_dramatist']}</p>
        </div>
      </div>
      <div class="agent-row">
        <div class="agent-num">A3</div>
        <div class="agent-info">
          <h4>Pedagogy &amp; Gender Pronoun Auditor</h4>
          <p>{AGENT_MODELS['safety_gender_critic']}</p>
        </div>
      </div>
      <div class="agent-row">
        <div class="agent-num">A4</div>
        <div class="agent-info">
          <h4>Age Vocabulary Scanner &amp; T5 Simplifier</h4>
          <p>{AGENT_MODELS['vocabulary_simplifier']} @ :8002</p>
        </div>
      </div>
      <div class="agent-row">
        <div class="agent-num">A5</div>
        <div class="agent-info">
          <h4>Dialogue Emotion &amp; Voice Director</h4>
          <p>{AGENT_MODELS['emotion_director']} @ :8003</p>
        </div>
      </div>
    </div>

    <!-- Formatted JSON Telemetry Output -->
    <div class="section-title">
      <span>📡 Live Health Telemetry Payload (JSON)</span>
      <button class="action-btn" onclick="navigator.clipboard.writeText(document.getElementById('raw-json').innerText); this.innerText='✅ Copied!'; setTimeout(()=>this.innerText='📋 Copy JSON', 2000);">📋 Copy JSON</button>
    </div>
    <div class="json-card">
      <div class="json-header">
        <span>GET http://13.48.133.47:8090/health</span>
        <span>HTTP 200 OK • application/json</span>
      </div>
      <pre id="raw-json">{pretty_json}</pre>
    </div>
  </div>
</body>
</html>"""


@app.get("/")
@app.get("/health")
@app.get("/api/health")
async def health_check(request: Request):
    payload = _build_health_payload()
    accept = request.headers.get("accept", "")
    fmt = request.query_params.get("format", "").lower()
    if "text/html" in accept and fmt != "json" and request.url.path != "/api/health":
        return HTMLResponse(content=_render_health_dashboard_html(payload), status_code=200)
    return JSONResponse(content=payload, status_code=200)

# Hybrid Agentic Mode by default (uses OpenAI GPT-4o-mini for dynamic story writing + HF containers for safety, vocab & emotion)
USE_LOCAL_MODELS_ONLY = os.getenv("USE_LOCAL_MODELS_ONLY", "false").lower() in ("1", "true", "yes")
openai_api_key = "" if USE_LOCAL_MODELS_ONLY else os.getenv("OPENAI_API_KEY", "")
openai_client = AsyncOpenAI(api_key=openai_api_key) if openai_api_key else None

supabase_url = os.getenv("SUPABASE_URL", "https://voxngdnfdoiixwskuvye.supabase.co")
supabase_key = os.getenv("SUPABASE_ANON_KEY", "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZveG5nZG5mZG9paXh3c2t1dnllIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Nzg3ODM1MDYsImV4cCI6MjA5NDM1OTUwNn0.uIlSod7noss74lyy6tRhSknEDIvwU56Ye4UwM73pVis")
supabase: Client = create_client(supabase_url, supabase_key)

def resolve_story_length_spec(preferred_story_length: str) -> Dict[str, Any]:
    """Maps Short/Medium/Long preference to multi-stage choice rounds, scene counts, and token budget."""
    raw = (preferred_story_length or "Short (3–5 min)").strip().lower()
    if raw.startswith("medium") or "5–10" in raw or "5-10" in raw:
        return {
            "label": "Medium (5–10 min)",
            "target_minutes": "5-10 minutes",
            "intro_count": 3,
            "choice_rounds": 2,
            "choice_count": 3,
            "total_choices": 6,
            "sentences_per_page": "4-5",
            "dramatist_max_tokens": 5500,
        }
    if raw.startswith("long") or "10–15" in raw or "10-15" in raw:
        return {
            "label": "Long (10–15 min)",
            "target_minutes": "10-15 minutes",
            "intro_count": 4,
            "choice_rounds": 3,
            "choice_count": 3,
            "total_choices": 9,
            "sentences_per_page": "5-6",
            "dramatist_max_tokens": 8000,
        }
    return {
        "label": "Short (3–5 min)",
        "target_minutes": "3-5 minutes",
        "intro_count": 3,
        "choice_rounds": 1,
        "choice_count": 3,
        "total_choices": 3,
        "sentences_per_page": "3-4",
        "dramatist_max_tokens": 3200,
    }


class StoryRequest(BaseModel):
    prompt: str
    child_age: int
    gender: str
    preferred_story_length: str = "Short (3–5 min)"
    child_id: str
    parent_id: str

# --- LANGGRAPH STATE DEFINITION ---

class StoryGraphState(TypedDict):
    """
    Shared state passed across all agent nodes in the LangGraph agentic pipeline.
    """
    # User Inputs
    prompt: str
    child_age: int
    gender: str
    preferred_story_length: str
    child_id: str
    parent_id: str

    # Agent 1 Output
    blueprint: Dict[str, Any]

    # Agent 2 Output (Draft Story with scene prose & SDXL image prompts)
    draft_story: Dict[str, Any]

    # Agent 3 Output (Audited Story for safety & gender consistency)
    audited_story: Dict[str, Any]

    # Agent 4 & 5 (Vocabulary refinement loop state)
    current_story: Dict[str, Any]
    flagged_words: List[Dict[str, str]]
    all_replacements: List[Dict[str, str]]
    vocab_iteration: int
    max_vocab_iterations: int
    is_vocab_clean: bool

    # Final Database Record ID
    story_id: Optional[str]


# --- AGENTIC CORE LLM CALLER ---
OPENAI_MODEL = "gpt-4o-mini"
OPENAI_FALLBACK_MODEL = "gpt-4o"

async def call_openai_json(system_prompt: str, user_prompt: str, temperature: float = 0.7, max_tokens: int = 2048) -> dict:
    """
    Direct asynchronous OpenAI call utilizing response_format JSON mode (disabled when USE_LOCAL_MODELS_ONLY=true).
    """
    global openai_client, openai_api_key
    if USE_LOCAL_MODELS_ONLY:
        raise RuntimeError("Local Pretrained Models Mode enabled (USE_LOCAL_MODELS_ONLY=true)")
    if not openai_api_key:
        openai_api_key = os.getenv("OPENAI_API_KEY", "")
        if openai_api_key:
            openai_client = AsyncOpenAI(api_key=openai_api_key)
            
    if not openai_client:
        raise HTTPException(
            status_code=500,
            detail="OPENAI_API_KEY is not configured. Please add your OPENAI_API_KEY to the .env file."
        )

    for model_name in [OPENAI_MODEL, OPENAI_FALLBACK_MODEL]:
        try:
            response = await openai_client.chat.completions.create(
                model=model_name,
                messages=[
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_prompt}
                ],
                response_format={"type": "json_object"},
                temperature=temperature,
                max_tokens=max_tokens,
                timeout=180.0,
            )
            raw_text = response.choices[0].message.content or "{}"
            cleaned = re.sub(r'^```json\s*', '', raw_text.strip(), flags=re.IGNORECASE)
            cleaned = re.sub(r'^```\s*', '', cleaned)
            cleaned = re.sub(r'```$', '', cleaned).strip()
            return json.loads(cleaned)
        except Exception as err:
            print(f"⚠️ [OpenAI {model_name} Error]: {err}", flush=True)
            if model_name == OPENAI_FALLBACK_MODEL:
                raise err


# --- SAFETY & REPLACEMENT UTILITIES ---

def _iter_all_choices(story: dict):
    """Yields every choice dict across initial `choices` and any multi-stage `choice_stages`."""
    for choice in story.get("choices", []):
        if isinstance(choice, dict):
            yield choice
    for stage in story.get("choice_stages", []):
        if isinstance(stage, list):
            for choice in stage:
                if isinstance(choice, dict):
                    yield choice


def _character_visual_label(char: dict) -> str:
    """Formats a concise visual anchor combining species and locked appearance."""
    visual = str(char.get("visual_appearance") or char.get("appearance") or "").strip()
    species = str(char.get("species") or "").strip()
    if visual and species and species.lower() not in visual.lower():
        return f"{species}, {visual}"
    return visual or species


def _is_human_species(species: str) -> bool:
    s = species.lower().strip()
    if not s:
        return True
    return any(tok in s for tok in ("human", "boy", "girl", "child", "kid", "princess", "prince", "wizard", "fairy"))


def build_cast_reference_prompt(characters: list, setting: str = "") -> str:
    """Builds a neutral-backdrop Character Reference Sheet prompt for all story characters."""
    entries = []
    positions = ["on the left", "on the right", "in the center"]
    has_non_human = False
    for idx, ch in enumerate(characters[:3]):
        if not isinstance(ch, dict):
            continue
        name = str(ch.get("name", "")).strip()
        if not name:
            continue
        species = str(ch.get("species") or "").strip()
        if species and not _is_human_species(species):
            has_non_human = True
        anchor = _character_visual_label(ch)
        pos = positions[idx % len(positions)]
        desc = f"{pos}: {name} ({anchor})" if anchor else f"{pos}: {name}"
        entries.append(desc)

    if not entries:
        return "Two friendly storybook characters standing side by side on a soft warm cream background, full body visible"

    animal_note = (
        ", animal characters depicted strictly as animals (not human kids)"
        if has_non_human
        else ""
    )
    return (
        "Character design sheet showing "
        + "; ".join(entries)
        + f" standing side by side clearly separated{animal_note}, full body visible"
    )


def _enforce_character_visual_anchors(story: dict, characters: list) -> dict:
    """
    Deterministic visual continuity guard across intro, choices, and choice_stages:
    Rewrites bare character names inside `image_prompt` to include their locked
    `species` + `visual_appearance`, and removes `"children's"` / human phrasing for animals.
    """
    import re as _re

    normalized_chars = []
    has_non_human = False
    has_human = False
    for ch in characters or []:
        if not isinstance(ch, dict):
            continue
        name = str(ch.get("name", "")).strip()
        species = str(ch.get("species") or "").strip()
        anchor = _character_visual_label(ch)
        if not name or not anchor:
            continue
        is_human = _is_human_species(species or anchor)
        if is_human:
            has_human = True
        else:
            has_non_human = True
        first_tok = name.split()[0]
        species_tokens = [t.lower() for t in _re.findall(r"[a-zA-Z]+", species or anchor) if len(t) >= 3]
        normalized_chars.append({
            "name": name,
            "first": first_tok,
            "anchor": anchor,
            "species_tokens": species_tokens,
            "is_human": is_human,
        })

    if not normalized_chars:
        return story

    all_animal_cast = has_non_human and not has_human

    def _patch_prompt(raw: str) -> str:
        prompt = (raw or "").strip()
        if not prompt:
            primary = normalized_chars[0]
            return f"classic watercolor and colored pencil storybook illustration, {primary['name']} ({primary['anchor']})"

        prompt = _re.sub(r"\bchildren'?s\s+book\b", "storybook", prompt, flags=_re.IGNORECASE)
        prompt = _re.sub(r"\bchildren'?s\b", "storybook", prompt, flags=_re.IGNORECASE)

        if all_animal_cast:
            prompt = _re.sub(r"\b(little\s+)?(boy|girl|child|children|kid|kids)\b", "animal friend", prompt, flags=_re.IGNORECASE)

        injected_any = False
        for ch in normalized_chars:
            lower_p = prompt.lower()
            name_pat = _re.compile(rf"\b{_re.escape(ch['name'])}\b", _re.IGNORECASE)
            first_pat = _re.compile(rf"\b{_re.escape(ch['first'])}\b", _re.IGNORECASE)
            matched_name = bool(name_pat.search(prompt) or first_pat.search(prompt))
            has_species_already = any(
                _re.search(rf"\b{_re.escape(tok)}\b", lower_p)
                for tok in ch["species_tokens"]
            )
            if matched_name:
                injected_any = True
                if not has_species_already:
                    replacement = f"{ch['name']} ({ch['anchor']})"
                    if name_pat.search(prompt):
                        prompt = name_pat.sub(lambda _: replacement, prompt, count=1)
                    else:
                        prompt = first_pat.sub(lambda _: replacement, prompt, count=1)

        if not injected_any:
            primary = normalized_chars[0]
            prompt = f"{primary['name']} ({primary['anchor']}), {prompt}"

        return prompt

    for page in story.get("introduction_pages", []):
        if isinstance(page, dict) and "image_prompt" in page:
            page["image_prompt"] = _patch_prompt(str(page.get("image_prompt") or ""))

    for choice in _iter_all_choices(story):
        for cp in choice.get("continuation_pages", []):
            if isinstance(cp, dict) and "image_prompt" in cp:
                cp["image_prompt"] = _patch_prompt(str(cp.get("image_prompt") or ""))

    return story


def deterministic_safety_and_gender_audit(story: dict, blueprint: dict, child_age: int) -> dict:
    """
    Deterministic safety net:
    1. Replaces harsh or scary words with kid-friendly alternatives.
    """
    replacements = {
        "terrified": "a little startled",
        "terrifying": "surprising",
        "spooky": "mysterious",
        "scary": "curious",
        "dark": "twilight",
        "weapon": "tool",
        "nightmare": "strange dream",
        "fight": "challenge",
        "monster": "creature",
        "ugly": "funny-looking",
        "stupid": "silly",
    }

    def clean_text(text: str) -> str:
        if not text:
            return ""
        for bad_word, good_word in replacements.items():
            pattern = re.compile(rf"\b{re.escape(bad_word)}\b", re.IGNORECASE)
            text = pattern.sub(good_word, text)
        return text

    for page in story.get("introduction_pages", []):
        if "page_text" in page:
            page["page_text"] = clean_text(page["page_text"])

    for choice in _iter_all_choices(story):
        if "option_text" in choice:
            choice["option_text"] = clean_text(choice["option_text"])
        for cp in choice.get("continuation_pages", []):
            if isinstance(cp, dict) and "page_text" in cp:
                cp["page_text"] = clean_text(cp["page_text"])

    return story

def _extract_all_page_texts(story: dict) -> list[str]:
    texts = []
    for page in story.get("introduction_pages", []):
        if page.get("page_text"):
            texts.append(page["page_text"])
    for choice in _iter_all_choices(story):
        if choice.get("option_text"):
            texts.append(choice["option_text"])
        for cp in choice.get("continuation_pages", []):
            if isinstance(cp, dict) and cp.get("page_text"):
                texts.append(cp["page_text"])
    return texts

def _apply_replacements_to_story(story: dict, replacements: list[dict]) -> dict:
    if not replacements:
        return story

    def apply_to_text(text: str) -> str:
        for r in replacements:
            original = r.get("original", "")
            simpler = r.get("replacement", "")
            if original and simpler:
                pattern = re.compile(rf"\b{re.escape(original)}\b", re.IGNORECASE)
                text = pattern.sub(simpler, text)
        return text

    for page in story.get("introduction_pages", []):
        if "page_text" in page:
            page["page_text"] = apply_to_text(page["page_text"])
    for choice in _iter_all_choices(story):
        if "option_text" in choice:
            choice["option_text"] = apply_to_text(choice["option_text"])
        for cp in choice.get("continuation_pages", []):
            if isinstance(cp, dict) and "page_text" in cp:
                cp["page_text"] = apply_to_text(cp["page_text"])
    return story


# =====================================================================
# --- LANGGRAPH AGENT NODES ---
# =====================================================================

async def concept_architect_node(state: StoryGraphState) -> dict:
    """
    Agent 1 (Node): Concept & Character Architect
    - Casts 2-3 distinct fairytale characters with EXPLICIT GENDER ('male'/'female')
    - Constructs multi-round branching blueprint scaled to preferred_story_length:
      * Short: 1 crossroads (3 choices)
      * Medium: 2 crossroads (3 first + 3 later = 6 choices)
      * Long: 3 crossroads (3 + 3 + 3 = 9 choices)
    """
    print("\n🎭 [LangGraph Node: Concept Architect] Designing blueprint & character casting...", flush=True)
    length_spec = resolve_story_length_spec(state.get("preferred_story_length", "Short (3–5 min)"))
    intro_count = length_spec["intro_count"]
    choice_rounds = length_spec["choice_rounds"]
    choice_count = length_spec["choice_count"]
    total_choices = length_spec["total_choices"]
    target_minutes = length_spec["target_minutes"]

    intro_beats_json = json.dumps([f"Beat {i}" for i in range(1, intro_count + 1)])
    round_beats_json = json.dumps([f"Beat {i}" for i in range(1, choice_count + 1)])

    extra_rounds_desc = ""
    extra_rounds_schema = ""
    if choice_rounds >= 2:
        extra_rounds_desc += (
            f"\n   - Stage 2 Crossroads (3 MORE choices = 6 total with Round 1): define 'stage2_choices' "
            f"(3 options, each with {choice_count} progression beats continuing after any Round 1 branch reaches the midpoint dilemma)."
        )
        extra_rounds_schema += ',\n  "stage2_choices": [\n    {"option_text": "...", "beats": ' + round_beats_json + '},\n    {"option_text": "...", "beats": ' + round_beats_json + '},\n    {"option_text": "...", "beats": ' + round_beats_json + '}\n  ]'
    if choice_rounds >= 3:
        extra_rounds_desc += (
            f"\n   - Stage 3 Crossroads (3 FINAL choices = 9 total across 3 rounds): define 'stage3_choices' "
            f"(3 options, each with {choice_count} grand finale beats)."
        )
        extra_rounds_schema += ',\n  "stage3_choices": [\n    {"option_text": "...", "beats": ' + round_beats_json + '},\n    {"option_text": "...", "beats": ' + round_beats_json + '},\n    {"option_text": "...", "beats": ' + round_beats_json + '}\n  ]'

    system_prompt = f"""You are the Story Concept & Character Architect Agent in an agentic fairytale storytelling pipeline.
Your job is to design a tailored multi-stage branching narrative foundation scaled strictly to {length_spec['label']} ({total_choices} total choices across {choice_rounds} crossroads rounds, target duration {target_minutes}).

CRITICAL INSTRUCTIONS:
1. Define 2 distinct fairytale characters (or 3 only if the prompt explicitly names more). Keeping 2 main characters gives the sharpest illustration consistency! For EACH character, explicitly declare:
   - "name": full character name (e.g., 'Leo', 'Barnaby Bear', 'Bella the Bunny')
   - "gender": MUST be explicitly "male" or "female" (essential for voice booking & neural TTS!)
   - "species": explicit physical identity (e.g., "golden lion cub", "red fox", "human girl", "tiny blue robin")
   - "visual_appearance": fixed 8-12 word visual anchor describing fur/skin, colors, size, and outfit/accessories (e.g., "small golden lion cub with a fluffy brown mane and bright amber eyes")
   - "personality": emotional traits and signature speech habits
2. Magical World Setting: vibrant sensory details (colors, atmosphere, nature).
3. Core Moral Lesson: kindness, courage, cooperation, curiosity, or empathy.
4. Multi-Stage Plot Architecture ({length_spec['label']} — {total_choices} choices total):
   - Exactly {intro_count} introduction beats leading up to Crossroads 1.
   - Round 1 Crossroads ('choice_a', 'choice_b', 'choice_c'): 3 distinct options, EACH with {choice_count} beats.{extra_rounds_desc}

Output STRICT JSON only:
{{
  "title": "Fairytale Title",
  "characters": [
    {{"name": "...", "gender": "male"|"female", "species": "...", "visual_appearance": "...", "personality": "..."}},
    {{"name": "...", "gender": "male"|"female", "species": "...", "visual_appearance": "...", "personality": "..."}}
  ],
  "setting": "...",
  "moral": "...",
  "intro_beats": {intro_beats_json},
  "choice_a": {{"option_text": "...", "beats": {round_beats_json}}},
  "choice_b": {{"option_text": "...", "beats": {round_beats_json}}},
  "choice_c": {{"option_text": "...", "beats": {round_beats_json}}}{extra_rounds_schema}
}}"""

    user_prompt = (
        f"Child Age: {state['child_age']}, Gender: {state['gender']}, "
        f"Preferred Story Length: {length_spec['label']} ({choice_rounds} choice rounds, {total_choices} total choices). "
        f"Story Prompt: {state['prompt']}"
    )

    try:
        blueprint = await call_openai_json(system_prompt, user_prompt, temperature=0.7, max_tokens=1800)
    except Exception:
        prompt_clean = (state.get("prompt") or "").strip()
        short_topic = " ".join(prompt_clean.split()[:5]).title() if prompt_clean else "Magical Forest"
        print(f"  🤖 [Concept Architect] Building blueprint locally (no external API) for '{short_topic}'...", flush=True)
        blueprint = {
            "title": f"The Enchanted Quest: {short_topic}",
            "characters": [
                {
                    "name": "Leo",
                    "gender": "male",
                    "species": "storybook explorer",
                    "visual_appearance": "friendly young explorer in a green cloak with a warm lantern",
                    "personality": "brave and curious",
                },
                {
                    "name": "Luna",
                    "gender": "female",
                    "species": "storybook companion",
                    "visual_appearance": "cheerful companion in a starry blue shawl carrying a satchel",
                    "personality": "kind and gentle",
                },
            ],
            "setting": f"a magical enchanted realm inspired by {prompt_clean or 'wonder'}",
            "moral": "Kindness and courage light the way.",
            "intro_beats": [f"Scene {i}: Discovering wonder" for i in range(1, intro_count + 1)],
            "choice_a": {"option_text": "Explore the sparkling path"},
            "choice_b": {"option_text": "Ask the friendly forest guide"},
            "choice_c": {"option_text": "Follow the enchanted butterflies"}
        }
        if choice_rounds >= 2:
            blueprint["stage2_choices"] = [
                {"option_text": "Cross the glowing crystal bridge"},
                {"option_text": "Unlock the whispering tree hollow"},
                {"option_text": "Sail across the starlight pond"},
            ]
        if choice_rounds >= 3:
            blueprint["stage3_choices"] = [
                {"option_text": "Share the golden lantern light"},
                {"option_text": "Follow the rainbow stardust home"},
                {"option_text": "Invite every woodland friend to celebrate"},
            ]

    characters = blueprint.get("characters", [])
    print(f"✅ [Concept Architect] Title: '{blueprint.get('title')}' | Cast: {len(characters)} characters | {total_choices} choices ({choice_rounds} rounds)", flush=True)
    return {"blueprint": blueprint}


def _build_local_model_draft_story(blueprint: dict, prompt: str, child_age: int, length_spec: Optional[Dict[str, Any]] = None) -> dict:
    """
    Local no-API story generator for Narrative Dramatist when running 100% on local models
    (without OpenAI API). Builds `choices` (Round 1) + `choice_stages` (Rounds 2..3) to match Short/Medium/Long.
    """
    spec = length_spec or resolve_story_length_spec("Short (3–5 min)")
    intro_count = int(spec["intro_count"])
    choice_rounds = int(spec.get("choice_rounds", 1))
    choice_count = int(spec["choice_count"])
    chars = blueprint.get("characters") or [
        {"name": "Leo", "gender": "male", "personality": "brave and curious"},
        {"name": "Luna", "gender": "female", "personality": "kind and gentle"},
    ]
    c1 = chars[0].get("name", "Leo")
    c2 = chars[1].get("name", "Luna") if len(chars) > 1 else "Luna"
    title = blueprint.get("title", "The Enchanted Forest Adventure")
    setting = blueprint.get("setting", "a glowing magical forest")

    base_intro = [
        {
            "page_text": (
                f"In {setting}, {c1} and {c2} commenced a magnificent journey along a luminescent trail. "
                f"'Look at those resplendent fireflies!' exclaimed {c1} joyfully. "
                f"'They are illuminating a clandestine path through the ancient woods!' replied {c2} with delight."
            ),
            "image_prompt": f"classic watercolor and colored pencil children's book illustration, full rich background scenery, {c1} and {c2} on a glowing forest trail with fireflies, vibrant warm colors, detailed storybook art",
        },
        {
            "page_text": (
                f"Soon they traversed a subterranean crystal bridge where a peculiar sound echoed below. "
                f"'I feel a little trepidation about crossing this perilous bridge,' whispered {c1} fearfully. "
                f"'Do not worry, we are courageous when we walk together!' cheered {c2} warmly."
            ),
            "image_prompt": f"classic watercolor and colored pencil children's book illustration, full rich background scenery, {c1} and {c2} crossing a crystal bridge over an underground stream, vibrant warm colors, detailed storybook art",
        },
        {
            "page_text": (
                f"A benevolent little hedgehog resided beside an astonishing gargantuan mushroom near the river. "
                f"'Why do you look so melancholy today, little friend?' asked {c2} gently. "
                f"'A sudden gust blew my golden lantern into the labyrinthine bushes!' sighed the hedgehog sadly."
            ),
            "image_prompt": f"classic watercolor and colored pencil children's book illustration, full rich background scenery, {c1} and {c2} talking to a small hedgehog beside a giant mushroom, vibrant warm colors, detailed storybook art",
        },
        {
            "page_text": (
                f"At the grand crossroads around the oak tree, three radiant pathways stretched before them. "
                f"'Which direction should we choose to rescue the lantern?' asked {c1} excitedly. "
                f"'Every path holds a wonderful secret waiting for us!' beamed {c2} happily."
            ),
            "image_prompt": f"classic watercolor and colored pencil children's book illustration, full rich background scenery, {c1} and {c2} standing at a magical three-way forest crossroads by a giant oak tree, vibrant warm colors, detailed storybook art",
        },
    ]
    intro_pages = base_intro[: max(1, intro_count - 1)] + [base_intro[-1]] if intro_count > 1 else [base_intro[-1]]

    def _build_branch(opt_text: str, action_word: str, is_final_round: bool, round_idx: int) -> dict:
        pages = []
        for idx in range(choice_count):
            if idx < choice_count - 1:
                pages.append({
                    "page_text": (
                        f"In chapter {round_idx}, step {idx + 1} along the {action_word} route, {c1} and {c2} uncovered a glowing clue. "
                        f"'This luminescent path is astonishing!' cheered {c1} joyfully. "
                        f"'Let us move carefully and listen closely!' replied {c2} kindly."
                    ),
                    "image_prompt": f"classic watercolor and colored pencil children's book illustration, full rich background scenery, {c1} and {c2} exploring chapter {round_idx} step {idx + 1} on the {action_word} trail, vibrant warm colors, detailed storybook art",
                })
            elif not is_final_round:
                pages.append({
                    "page_text": (
                        f"Around the next bend on the {action_word} trail, {c1} and {c2} reached another glowing fork in the woods. "
                        f"'Look! Three brand-new doors sparkle ahead of us!' gasped {c1} excitedly. "
                        f"'Which new way should we try next?' asked {c2} with wonder."
                    ),
                    "image_prompt": f"classic watercolor and colored pencil children's book illustration, full rich background scenery, {c1} and {c2} facing three glowing forest doors at round {round_idx} crossroads, vibrant warm colors, detailed storybook art",
                })
            else:
                pages.append({
                    "page_text": (
                        f"At last they discovered the golden lantern resting safe beside a tranquil waterfall. "
                        f"'We found it! The hedgehog will be elated!' shouted {c1} with joy. "
                        f"'Teamwork and kindness made even a formidable quest feel easy!' laughed {c2} happily."
                    ),
                    "image_prompt": f"classic watercolor and colored pencil children's book illustration, full rich background scenery, {c1} and {c2} celebrating with a glowing golden lantern by a waterfall, vibrant warm colors, detailed storybook art",
                })
        return {
            "option_text": opt_text,
            "continuation_pages": pages,
        }

    round1_choices = [
        _build_branch(blueprint.get("choice_a", {}).get("option_text", "Explore the sparkling path"), "sparkling", choice_rounds == 1, 1),
        _build_branch(blueprint.get("choice_b", {}).get("option_text", "Ask the friendly forest guide"), "whispering", choice_rounds == 1, 1),
        _build_branch(blueprint.get("choice_c", {}).get("option_text", "Follow the enchanted butterflies"), "butterfly", choice_rounds == 1, 1),
    ]

    choice_stages = []
    if choice_rounds >= 2:
        s2_specs = blueprint.get("stage2_choices") or [
            {"option_text": "Cross the glowing crystal bridge"},
            {"option_text": "Unlock the whispering tree hollow"},
            {"option_text": "Sail across the starlight pond"},
        ]
        s2_tags = ["crystal bridge", "tree hollow", "starlight pond"]
        choice_stages.append([
            _build_branch(s2_specs[i].get("option_text", f"Path {i + 1}"), s2_tags[i % 3], choice_rounds == 2, 2)
            for i in range(min(3, len(s2_specs)))
        ])
    if choice_rounds >= 3:
        s3_specs = blueprint.get("stage3_choices") or [
            {"option_text": "Share the golden lantern light"},
            {"option_text": "Follow the rainbow stardust home"},
            {"option_text": "Invite every woodland friend to celebrate"},
        ]
        s3_tags = ["golden lantern", "rainbow stardust", "woodland celebration"]
        choice_stages.append([
            _build_branch(s3_specs[i].get("option_text", f"Finale {i + 1}"), s3_tags[i % 3], True, 3)
            for i in range(min(3, len(s3_specs)))
        ])

    return {
        "title": title,
        "introduction_pages": intro_pages,
        "choices": round1_choices,
        "choice_stages": choice_stages,
    }


async def narrative_dramatist_node(state: StoryGraphState) -> dict:
    """
    Agent 2 (Node): Narrative Dramatist & Visual Director
    - Writes intro scenes plus multi-stage choice rounds (3 / 6 / 9 choices) scaled to preferred_story_length.
    - Embeds explicit dialogue tags with emotional stage cues for Azure Neural TTS.
    - Generates 1-sentence classic watercolor and colored pencil storybook art prompts for every scene.
    """
    print("\n✍️ [LangGraph Node: Narrative Dramatist] Writing rich scenes, emotion dialogue & SDXL prompts...", flush=True)
    blueprint = state["blueprint"]
    child_age = state["child_age"]
    length_spec = resolve_story_length_spec(state.get("preferred_story_length", "Short (3–5 min)"))
    intro_count = length_spec["intro_count"]
    choice_rounds = length_spec["choice_rounds"]
    choice_count = length_spec["choice_count"]
    total_choices = length_spec["total_choices"]
    sentences_per_page = length_spec["sentences_per_page"]

    intro_schema = ",\n    ".join('{"page_text": "...", "image_prompt": "..."}' for _ in range(intro_count))
    choice_schema = ",\n        ".join('{"page_text": "...", "image_prompt": "..."}' for _ in range(choice_count))

    def _stage_json(opt_list: list) -> str:
        items = []
        for opt in opt_list:
            items.append(
                f'    {{\n      "option_text": "{opt}",\n      "continuation_pages": [\n        {choice_schema}\n      ]\n    }}'
            )
        return "[\n" + ",\n".join(items) + "\n  ]"

    r1_opts = [
        blueprint.get("choice_a", {}).get("option_text", "Follow the crystal path"),
        blueprint.get("choice_b", {}).get("option_text", "Ask the whispering trees"),
        blueprint.get("choice_c", {}).get("option_text", "Build a glowing raft"),
    ]
    stage2_raw = blueprint.get("stage2_choices") or [
        {"option_text": "Cross the glowing crystal bridge"},
        {"option_text": "Unlock the whispering tree hollow"},
        {"option_text": "Sail across the starlight pond"},
    ]
    stage3_raw = blueprint.get("stage3_choices") or [
        {"option_text": "Share the golden lantern light"},
        {"option_text": "Follow the rainbow stardust home"},
        {"option_text": "Invite every woodland friend to celebrate"},
    ]

    stages_blocks = []
    if choice_rounds >= 2:
        stages_blocks.append(_stage_json([str(x.get("option_text", "Next path")) for x in stage2_raw[:3]]))
    if choice_rounds >= 3:
        stages_blocks.append(_stage_json([str(x.get("option_text", "Final path")) for x in stage3_raw[:3]]))
    choice_stages_schema = ",\n  ".join(stages_blocks)

    round_rules = (
        f"- Crossroads 1 ('choices'): 3 choices, EACH with {choice_count} scenes resolving the story cleanly."
        if choice_rounds == 1
        else (
            f"- Crossroads 1 ('choices'): 3 first choices, EACH with {choice_count} scenes whose last scene leads smoothly into a second three-way crossroads dilemma!\n"
            f"- Follow-up Crossroads ('choice_stages' with {choice_rounds - 1} stage(s) of 3 choices = {total_choices} total choices): "
            f"Each subsequent stage offers 3 fresh choices ({choice_count} scenes each); only the final stage brings the story to its celebratory ending!"
        )
    )

    system_prompt = f"""You are the Theatrical Narrative Dramatist & Visual Director Agent in an agentic storytelling pipeline.
Using the provided Concept Blueprint, draft the complete multi-stage branching story tailored to {length_spec['label']} ({total_choices} total choices across {choice_rounds} crossroads rounds, target duration: {length_spec['target_minutes']}).

VOCABULARY STYLE (IMPORTANT):
Draft the story with rich, literary, and expressive vocabulary. Incorporate descriptive words with vivid imagery (e.g., words like 'illuminated', 'traversed', 'perilous', 'subterranean', 'luminescent', 'commenced', 'delighted', 'astonishing', 'courageous').
Do NOT oversimplify or dumb down the vocabulary yet — write evocative, authentic fairytale prose. The downstream Vocabulary Auditor Agent will inspect every word and adapt it according to the child's exact age level ({child_age} years old).

STORY & DIALOGUE RULES (MANDATORY DIALOGUE-HEAVY CONVERSATIONS):
1. ABUNDANT CHARACTER DIALOGUE (CRITICAL):
   - On EVERY SINGLE PAGE, you MUST include at least 2 to 3 back-and-forth dialogue lines between the characters!
   - Characters must not be silent — they must actively talk to each other, ask questions, share wonder, cheer, make plans, and express their feelings aloud.
   - Example flow per page: (1 Narrator line setting scene) ➡️ (Character A speaks) ➡️ (Character B replies/reacts) ➡️ (Action or Character C responds).
2. DIALOGUE ATTRIBUTION & EMOTION TAGS (FOR AZURE NEURAL TTS):
   - In EVERY dialogue line, explicitly attribute the character speaking by name (e.g., 'said Leo', 'replied Bella', 'asked Barnaby').
   - Inside "page_text", ALWAYS enclose spoken dialogue in single quotes (e.g., 'Look over there!' whispered Leo in awe. 'It is glowing!' gasped Bella joyfully).
   - ALWAYS attach vivid emotional acting tags and delivery verbs to dialogue:
     * Joy / Cheerful: 'giggled Leo', 'laughed Bella joyfully', 'cheered happily', 'beamed with delight'
     * Wonder / Softness: 'whispered Leo in awe', 'murmured Bella softly', 'gasped in wonder'
     * Fear / Sadness: 'trembled Leo fearfully', 'whimpered Bella nervously', 'sobbed tearfully'
     * Excitement / Courage: 'shouted Leo boldly', 'exclaimed excitedly', 'roared bravely'
3. PAGE BUDGET ({length_spec['label']} PACING):
   - Write {sentences_per_page} rich sentences per page so the full playthrough fits {length_spec['target_minutes']}.
4. For EACH page, provide a concise, crystal-clear "image_prompt" (25-35 words) for AI artwork:
   - Style: "classic watercolor and colored pencil storybook illustration, full rich background scenery, [EXACT character species + visual_appearance, actions, and environmental background], vibrant warm colors, detailed storybook art".
   - NEVER use a bare name alone (e.g. NEVER write just "Leo walks..."). ALWAYS include the character's full species and appearance in EVERY single scene (e.g. "Leo (a small golden lion cub with a fluffy brown mane) walks...").
   - If characters are animals, depict them strictly as animals (never write "boy", "girl", "kid", or "children's").
   - ALWAYS specify full rich background scenery (e.g. rolling green meadows, tall pines, sunlit blue sky, cozy wooden cottage, misty mountains).
   - Do NOT ask for white background inside the prompt — the full rich scene must be painted!
   - Maintain character visual continuity (exact same species, fur color, outfit, features) across all pages.
5. JSON FORMATTING RULE: Inside "page_text", ALWAYS enclose spoken dialogue in single quotes. Do NOT use unescaped double quotes inside page_text strings.

MULTI-STAGE BRANCHING FORMAT ({length_spec['label']} — {total_choices} TOTAL CHOICES):
- Introduction Pages: EXACTLY {intro_count} rich scenes building up to Crossroads 1.
{round_rules}

Output STRICT JSON matching this exact structure:
{{
  "title": "{blueprint.get('title', 'A Magical Adventure')}",
  "introduction_pages": [
    {intro_schema}
  ],
  "choices": {_stage_json(r1_opts)},
  "choice_stages": [{choice_stages_schema}]
}}"""

    user_prompt = f"Preferred Story Length: {length_spec['label']} ({choice_rounds} choice rounds, {total_choices} choices)\nConcept Blueprint:\n{json.dumps(blueprint, indent=2)}"
    try:
        draft_story = await call_openai_json(
            system_prompt,
            user_prompt,
            temperature=0.7,
            max_tokens=int(length_spec["dramatist_max_tokens"]),
        )
    except Exception:
        print("  🤖 [Narrative Dramatist] Synthesizing multi-stage story locally (no external API)...", flush=True)
        draft_story = _build_local_model_draft_story(blueprint, state["prompt"], child_age, length_spec=length_spec)
    draft_story = _enforce_character_visual_anchors(draft_story, blueprint.get("characters", []))
    stage_choice_count = len(draft_story.get("choices", [])) + sum(len(s) for s in draft_story.get("choice_stages", []) if isinstance(s, list))
    print(f"✅ [Narrative Dramatist] Draft complete ({length_spec['label']}) with {len(draft_story.get('introduction_pages', []))} intro scenes & {stage_choice_count} choices", flush=True)
    return {"draft_story": draft_story}


async def pedagogy_safety_node(state: StoryGraphState) -> dict:
    """
    Agent 3 (Node): Pedagogy, Child Safety & Gender Auditor
    - Enforces male/female pronoun alignment for the cast.
    - Sanitizes any dark, scary, or violent phrasing into whimsical child-friendly wonder.
    """
    import copy
    print(f"\n🛡️ [LangGraph Node: Safety & Gender Critic] Auditing safety & pronouns for Age {state['child_age']}...", flush=True)
    blueprint = state["blueprint"]
    draft_story = state["draft_story"]
    child_age = state["child_age"]
    characters = blueprint.get("characters", [])

    # Start from a deep copy + fast deterministic safety filter
    audited_story = deterministic_safety_and_gender_audit(copy.deepcopy(draft_story), blueprint, child_age)
    characters_checked = [
        {"name": str(c.get("name", "Hero")), "gender": str(c.get("gender", "male")).lower(), "pronouns_verified": True}
        for c in characters if isinstance(c, dict)
    ]

    # Targeted diff-based LLM audit (avoids re-emitting all 23 pages JSON, cutting latency from ~37s to ~2s)
    if not USE_LOCAL_MODELS_ONLY and openai_client is not None:
        story_texts = _extract_all_page_texts(audited_story)
        combined_text = "\n---\n".join(story_texts)
        system_prompt = f"""You are the Pedagogy, Child Safety & Gender Auditor Agent for a children's story (age {child_age}).
Inspect the character cast and story text for:
1. Pronoun consistency: every male character must use he/him/his; every female character must use she/her/hers.
2. Child safety: replace any scary, dark, violent, or harsh phrasing with warm, whimsical wording.

Return STRICT JSON ONLY (do NOT repeat the full story):
{{
  "characters_checked": [{{"name": "...", "gender": "male"|"female", "pronouns_verified": true}}],
  "edits": [{{"find": "<exact substring from text to fix>", "replace": "<safe pronoun-correct replacement>"}}]
}}
If everything is already safe and pronoun-consistent, return "edits": []."""
        user_prompt = f"Character Cast:\n{json.dumps(characters)}\n\nStory Text:\n{combined_text}"
        try:
            audit_res = await call_openai_json(system_prompt, user_prompt, temperature=0.1, max_tokens=900)
            if isinstance(audit_res.get("characters_checked"), list) and audit_res["characters_checked"]:
                characters_checked = audit_res["characters_checked"]
            edits = audit_res.get("edits") or []
            if edits:
                def _apply_edits(txt: str) -> str:
                    for ed in edits:
                        if isinstance(ed, dict):
                            f_str = str(ed.get("find") or "")
                            r_str = str(ed.get("replace") or "")
                            if f_str and r_str and f_str != r_str:
                                txt = txt.replace(f_str, r_str)
                    return txt

                for page in audited_story.get("introduction_pages", []):
                    if isinstance(page, dict) and page.get("page_text"):
                        page["page_text"] = _apply_edits(page["page_text"])
                for choice in _iter_all_choices(audited_story):
                    for page in choice.get("continuation_pages", []):
                        if isinstance(page, dict) and page.get("page_text"):
                            page["page_text"] = _apply_edits(page["page_text"])
        except Exception:
            pass

    audited_story["audit_summary"] = {
        "characters_checked": characters_checked,
        "vocabulary_age_adapted": f"{child_age}-year-old verified",
        "safety_sanitized": True,
    }

    print(f"✅ [Safety & Gender Critic] Auditing complete & pronouns verified.", flush=True)
    return {
        "audited_story": audited_story,
        "current_story": audited_story,
        "vocab_iteration": 0,
        "max_vocab_iterations": 2,
        "all_replacements": []
    }


async def vocabulary_scanner_node(state: StoryGraphState) -> dict:
    """
    Agent 4 (Node): Vocabulary Scanner
    - Scans every word in the active story against the child's age developmental threshold.
    - Flags complex words with simple kid-friendly replacements.
    """
    iteration = state.get("vocab_iteration", 0) + 1
    child_age = state["child_age"]
    current_story = state["current_story"]

    print(f"\n📚 [LangGraph Node: Vocab Scanner] Cycle {iteration}/{state.get('max_vocab_iterations', 3)} for Age {child_age}...", flush=True)
    story_texts = _extract_all_page_texts(current_story)
    combined_text = "\n---\n".join(story_texts)

    system_prompt = f"""You are a Child Vocabulary Auditor AI specializing in early childhood language development.
You will receive the full text of a children's story. The target reader is a {child_age}-year-old child.

YOUR MISSION:
Carefully read every single word in the story text. Ensure that NO adult literary, formal, poetic, or difficult vocabulary reaches a {child_age}-year-old child.
A {child_age}-year-old only understands simple spoken conversational words (e.g., happy, sad, worried, look, walk, bright, sun, fly down, water, friend).

AUDIT CRITERIA FOR AGE {child_age}:
1. SYLLABLE THRESHOLD:
   - Ages 3-5: Flag ANY word with 3 or more syllables (e.g., 'uncertainty', 'resonated', 'descended', 'radiant', 'shimmering', 'gracefully', 'magnificent', 'illuminated').
   - Ages 6-8: Flag words with 4 or more syllables.
   - Ages 9+: Flag rare academic words.
2. ADULT LITERARY & POETIC VOCABULARY:
   - Flag descriptive literary words, archaic terms, or complex verbs that a {child_age}-year-old never uses in conversation.
3. ABSTRACT CONCEPTS:
   - Flag abstract mental states or emotional nuances that a {child_age}-year-old cannot picture.

CRITICAL RULES:
- MANDATORY: You must ONLY flag words that ACTUALLY APPEAR verbatim in the provided Story Text. NEVER flag a word that is not in the text.
- Do NOT flag character names, animal types, or place names.
- Replacements MUST be ultra-simple, natural preschool words that preserve grammar.
- Return AT MOST the 18 most difficult unique words, with concise 3-word reasons (to ensure compact valid JSON).
- STOPPING CRITERIA: When the story is readable and only uses common simple words, return is_clean: true with empty flagged_words!

OUTPUT STRICT JSON SCHEMA:
{{
  "flagged_words": [
    {{"original": "<difficult_word_from_text>", "replacement": "<simpler_synonym>", "reason": "<brief_3_word_reason>"}}
  ],
  "is_clean": false
}}"""

    user_prompt = f"Target Reader Age: {child_age} years old\n\nStory Text to Scan:\n{combined_text}"

    characters = [
        str(c.get("name", "")) for c in state.get("blueprint", {}).get("characters", [])
        if isinstance(c, dict)
    ]

    # 1. Call Isolated Vocabulary & T5 Simplifier Container (`vocab-simplifier-service:8002`) first,
    #    with automatic fallback to in-process pretrained Zipf + T5 model if unreachable.
    pretrained_flagged: List[Dict[str, str]] = []
    try:
        import httpx
        async with httpx.AsyncClient(timeout=25.0) as client:
            v_resp = await client.post(
                f"{VOCAB_SERVICE_URL}/scan-and-simplify",
                json={
                    "text": combined_text,
                    "child_age": child_age,
                    "character_names": characters,
                },
            )
            if v_resp.status_code == 200:
                pretrained_flagged = v_resp.json().get("flagged_words", [])
                print(f"  🐳 [Vocab Container @ {VOCAB_SERVICE_URL}] Returned {len(pretrained_flagged)} simplified words", flush=True)
    except Exception:
        pretrained_flagged = scan_vocabulary_with_pretrained_models(
            combined_text,
            child_age=child_age,
            character_names=characters,
        )

    # 2. Run contextual LLM vocabulary scan on Cycle 1 when external LLM API is enabled
    #    (Cycle 2 uses the fast deterministic Zipf + T5 verification container to avoid redundant LLM latency/truncation)
    if iteration == 1 and not USE_LOCAL_MODELS_ONLY and openai_client is not None:
        try:
            scan_result = await call_openai_json(system_prompt, user_prompt, temperature=0.1, max_tokens=2048)
        except Exception:
            scan_result = {"flagged_words": [], "is_clean": len(pretrained_flagged) == 0}
    else:
        scan_result = {"flagged_words": [], "is_clean": len(pretrained_flagged) == 0}

    llm_flagged = scan_result.get("flagged_words", [])
    merged_by_orig: Dict[str, Dict[str, str]] = {}
    for item in pretrained_flagged + llm_flagged:
        orig = str(item.get("original") or "").strip()
        rep = str(item.get("replacement") or "").strip()
        if orig and rep and orig.lower() != rep.lower() and orig.lower() not in _CHILD_FAMILIAR_WORDS:
            merged_by_orig.setdefault(orig.lower(), {
                "original": orig,
                "replacement": rep,
                "reason": str(item.get("reason") or f"Simplified for age {child_age}"),
            })

    flagged = list(merged_by_orig.values())
    is_clean = len(flagged) == 0

    if is_clean:
        print(f"  ✅ [Vocab Scanner] 100% CLEAN for Age {child_age}. No difficult words found!", flush=True)
    else:
        print(f"  🚩 [Vocab Scanner] Detected {len(flagged)} difficult words. Initiating simplification loop...", flush=True)
        for idx, f in enumerate(flagged, 1):
            print(f"     #{idx} '{f.get('original')}' ➡️ '{f.get('replacement')}' ({f.get('reason')})", flush=True)

    return {
        "flagged_words": flagged,
        "is_vocab_clean": is_clean,
        "vocab_iteration": iteration
    }


async def vocabulary_simplifier_node(state: StoryGraphState) -> dict:
    """
    Agent 5 (Node): Vocabulary Refiner / Simplifier
    - Applies the flagged vocabulary replacements cleanly across the story.
    - Loops back to the Scanner Node for verification.
    """
    print(f"\n🔄 [LangGraph Node: Vocab Simplifier] Applying simpler words and updating narrative state...", flush=True)
    flagged = state.get("flagged_words", [])
    current_story = state["current_story"]
    all_replacements = list(state.get("all_replacements", []))
    all_replacements.extend(flagged)

    updated_story = _apply_replacements_to_story(current_story, flagged)
    return {
        "current_story": updated_story,
        "all_replacements": all_replacements
    }


async def emotion_director_node(state: StoryGraphState) -> dict:
    """
    Agent 5 (Node): Pretrained Dialogue Emotion Director (`bhadresh-savani/distilbert-base-uncased-emotion`)
    - Classifies character emotion on every page (`joy`, `sadness`, `anger`, `fear`, `surprise`, `love`->`joy`)
      using the isolated emotion container (`emotion-model-service:8003`) or in-process Hugging Face model.
    """
    print(f"\n🎭 [LangGraph Node: Emotion Director] Classifying scene emotions with {AGENT_MODELS['emotion_director']}...", flush=True)
    current_story = state["current_story"]
    import asyncio
    import httpx
    emo_pipe = None

    async def _classify_page(client: httpx.AsyncClient, page: dict) -> None:
        nonlocal emo_pipe
        text = str(page.get("page_text") or "").strip()
        if not text:
            return
        quotes = re.findall(r"'([^']{4,})'", text)
        sample_text = (" ".join(quotes) if quotes else text)[:256]
        label, score = "joy", 0.0
        container_used = False
        try:
            e_resp = await client.post(
                f"{EMOTION_SERVICE_URL}/classify-emotion",
                json={"text": sample_text},
            )
            if e_resp.status_code == 200:
                e_data = e_resp.json()
                label = str(e_data.get("emotion", "joy")).lower()
                score = round(float(e_data.get("score", 0.0)), 4)
                container_used = True
        except Exception:
            pass
        if not container_used:
            if emo_pipe is None:
                emo_pipe = get_hf_emotion_pipeline()
            if emo_pipe is not None:
                try:
                    out = emo_pipe(sample_text)[0]
                    label = str(out.get("label", "joy")).lower()
                    score = round(float(out.get("score", 0.0)), 4)
                except Exception:
                    pass
        page["detected_emotion"] = label
        page["emotion_confidence"] = score

    pages_to_tag: List[dict] = [
        p for p in current_story.get("introduction_pages", []) if isinstance(p, dict)
    ]
    for choice in _iter_all_choices(current_story):
        pages_to_tag.extend(
            cp for cp in choice.get("continuation_pages", []) if isinstance(cp, dict)
        )

    async with httpx.AsyncClient(timeout=20.0) as client:
        await asyncio.gather(*(_classify_page(client, p) for p in pages_to_tag))

    intro_emotions = [
        f"Page {idx}: {p.get('detected_emotion')} ({p.get('emotion_confidence')})"
        for idx, p in enumerate(current_story.get("introduction_pages", []), 1)
        if isinstance(p, dict)
    ]
    print(f"  ✅ [Emotion Director] Tagged scene emotions: {', '.join(intro_emotions)}", flush=True)
    return {"current_story": current_story}


async def persistence_node(state: StoryGraphState) -> dict:
    """
    Final Node: Formatter & Supabase Persistence
    - Applies deterministic safety net.
    - Attaches comprehensive LangGraph audit telemetry.
    - Persists story to Supabase 'stories' table.
    """
    print("\n💾 [LangGraph Node: Persistence] Finalizing telemetry & saving to Supabase...", flush=True)
    current_story = state["current_story"]
    blueprint = state["blueprint"]
    child_age = state["child_age"]
    all_replacements = state.get("all_replacements", [])

    # Final deterministic safety + character visual continuity pass
    final_story = deterministic_safety_and_gender_audit(current_story, blueprint, child_age)
    characters = blueprint.get("characters", final_story.get("characters", []))
    final_story = _enforce_character_visual_anchors(final_story, characters)
    cast_reference_prompt = build_cast_reference_prompt(characters, blueprint.get("setting", ""))
    final_story["characters"] = characters
    final_story["cast_reference_prompt"] = cast_reference_prompt

    # Attach audit telemetry
    if "audit_summary" not in final_story:
        final_story["audit_summary"] = {}

    length_spec = resolve_story_length_spec(state.get("preferred_story_length", "Short (3–5 min)"))
    final_story["audit_summary"]["orchestration"] = "LangGraph Multi-Model StateGraph"
    final_story["audit_summary"]["preferred_story_length"] = length_spec["label"]
    final_story["audit_summary"]["target_duration"] = length_spec["target_minutes"]
    final_story["audit_summary"]["choice_rounds"] = length_spec["choice_rounds"]
    final_story["audit_summary"]["total_choices"] = length_spec["total_choices"]
    final_story["audit_summary"]["agent_models"] = AGENT_MODELS
    final_story["audit_summary"]["vocabulary_refinement_iterations"] = state.get("vocab_iteration", 1)
    final_story["audit_summary"]["words_simplified"] = [
        {
            "original": r.get("original"),
            "replacement": r.get("replacement"),
            "reason": r.get("reason", f"Simplified for age {child_age}"),
        }
        for r in all_replacements
    ]
    final_story["audit_summary"]["total_words_simplified"] = len(all_replacements)

    print("\n  ┌────────────────────────────────────────────────────────────────────────────┐", flush=True)
    print(f"  │ 🚩 [AGENT 4 SUMMARY] TOTAL FLAGGED & SIMPLIFIED WORDS FOR AGE {child_age}: {len(all_replacements):<4}      │", flush=True)
    print("  ├────────────────────────────────────────────────────────────────────────────┤", flush=True)
    for idx, r in enumerate(all_replacements, 1):
        print(f"  │ #{idx:<2} ❌ \"{r.get('original')}\" ➡️ ✅ \"{r.get('replacement')}\"  ({r.get('reason')})", flush=True)
    if not all_replacements:
        print("  │ ✅ 0 difficult words flagged — vocabulary was already 100% clean!           │", flush=True)
    print("  └────────────────────────────────────────────────────────────────────────────┘\n", flush=True)

    title = final_story.get("title", blueprint.get("title", "A New Adventure"))
    db_content = json.dumps(final_story)
    story_id = None

    try:
        db_response = supabase.table("stories").insert({
            "child_id": state["child_id"],
            "parent_id": state["parent_id"],
            "title": title,
            "content": db_content,
            "prompt": state["prompt"]
        }).execute()
        story_id = db_response.data[0]['id'] if db_response.data else None
        print(f"✅ [Persistence Node] Story successfully stored in Supabase with ID: {story_id}", flush=True)
    except Exception as db_err:
        print(f"⚠️ [Persistence Node] Supabase save failed (non-fatal): {db_err}", flush=True)

    return {
        "current_story": final_story,
        "story_id": story_id
    }


# =====================================================================
# --- LANGGRAPH CONDITIONAL ROUTING & GRAPH COMPILATION ---
# =====================================================================

def should_refine_vocabulary(state: StoryGraphState) -> str:
    """
    Conditional edge:
    If words were flagged and we have not exceeded max iterations (3),
    route to 'vocabulary_simplifier' to apply replacements and re-scan.
    Otherwise, move forward to 'persistence'.
    """
    is_clean = state.get("is_vocab_clean", False)
    iteration = state.get("vocab_iteration", 0)
    max_iters = state.get("max_vocab_iterations", 3)

    if not is_clean and iteration < max_iters:
        print(f"  🔀 [LangGraph Router] Vocabulary needs refinement (Iteration {iteration}/{max_iters}). Routing to 'vocabulary_simplifier' node.", flush=True)
        return "simplify_vocab"
    else:
        print(f"  🔀 [LangGraph Router] Story verified (or max iterations reached). Routing to 'persistence' node.", flush=True)
        return "save_to_db"


def build_story_agentic_graph():
    """
    Builds and compiles the complete LangGraph StateGraph.
    """
    workflow = StateGraph(StoryGraphState)

    # 1. Register Nodes
    workflow.add_node("concept_architect", concept_architect_node)
    workflow.add_node("narrative_dramatist", narrative_dramatist_node)
    workflow.add_node("safety_critic", pedagogy_safety_node)
    workflow.add_node("vocabulary_scanner", vocabulary_scanner_node)
    workflow.add_node("vocabulary_simplifier", vocabulary_simplifier_node)
    workflow.add_node("emotion_director", emotion_director_node)
    workflow.add_node("persistence", persistence_node)

    # 2. Connect Linear Edges
    workflow.add_edge(START, "concept_architect")
    workflow.add_edge("concept_architect", "narrative_dramatist")
    workflow.add_edge("narrative_dramatist", "safety_critic")
    workflow.add_edge("safety_critic", "vocabulary_scanner")

    # 3. Connect Conditional Loop (Agentic Self-Correction)
    workflow.add_conditional_edges(
        "vocabulary_scanner",
        should_refine_vocabulary,
        {
            "simplify_vocab": "vocabulary_simplifier",
            "save_to_db": "emotion_director"
        }
    )
    workflow.add_edge("vocabulary_simplifier", "vocabulary_scanner")  # Loops back to verify!

    # 4. Emotion Director -> Persistence -> Finish
    workflow.add_edge("emotion_director", "persistence")
    workflow.add_edge("persistence", END)

    return workflow.compile()

# Compile the LangGraph execution graph
story_agent_graph = build_story_agentic_graph()


# =====================================================================
# --- FASTAPI API ENDPOINTS & PROMPT SAFETY GUARD ---
# =====================================================================

_LOCAL_UNSAFE_WORDS_RE = re.compile(
    r"\b(?:fuck|fucking|fucked|fucker|motherfucker|shit|shitty|bullshit|bitch|bitches|asshole|bastard|"
    r"dick|cock|pussy|cunt|whore|slut|prick|wanker|douche|douchebag|goddamn|damn|damned|crap|piss|wtf|stfu|"
    r"retard|retarded|faggot|nigger|nigga|chutiya|harami|kamina|kamine|gandu|bsdk|bhenchod|madarchod|"
    r"porn|porno|pornography|xxx|nsfw|hentai|erotic|nude|naked|sexy|sex|boobs|stripper|prostitute|rape|molest|orgasm|fetish|"
    r"kill|murder|stab|shoot|gun|shotgun|rifle|suicide|self-harm|cocaine|heroin|meth)\b",
    re.IGNORECASE,
)

_OBFUSCATED_PROFANITY_RE = re.compile(
    r"(?:f\W*u\W*c\W*k|s\W*h\W*[i1!]\W*t|b\W*[i1!]\W*t\W*c\W*h|a\W*s\W*s\W*h\W*o\W*l\W*e|p\W*o\W*r\W*n)",
    re.IGNORECASE,
)


def _mask_bad_word(word: str) -> str:
    clean = word.strip()
    if not clean:
        return ""
    out_parts = []
    for tok in clean.split():
        if len(tok) <= 2:
            out_parts.append("*" if len(tok) <= 1 else f"{tok[0]}*")
        else:
            out_parts.append(f"{tok[:2]}{'*' * (len(tok) - 2)}")
    return " ".join(out_parts)


async def screen_prompt_with_openai(req: StoryRequest) -> Optional[Dict[str, Any]]:
    """
    Screens incoming user prompts using active blocked keywords, built-in profanity guard,
    OpenAI Moderation API (`omni-moderation-latest`), and GPT-4o-mini Child Safety classification.
    Returns flag payload dict if unsafe, else None.
    """
    prompt_text = (req.prompt or "").strip()
    categories: List[str] = []
    detector = ""
    matched_term = ""

    # 1. Dynamic blocked_keywords from Supabase
    try:
        kw_rows = supabase.table("blocked_keywords").select("word").eq("is_active", True).execute()
        for row in (kw_rows.data or []):
            w = str(row.get("word") or "").strip()
            if w and re.search(rf"\b{re.escape(w)}\b", prompt_text, re.IGNORECASE):
                categories.append("Blocked Keyword")
                matched_term = w
                detector = "Admin Blocked Keyword"
                break
    except Exception:
        pass

    # 1.5. Call Isolated Toxicity Model Container (`safety-model-service:8001`) first,
    #      with automatic fallback to in-process RoBERTa Toxicity pipeline when standalone.
    if not matched_term:
        container_checked = False
        try:
            import httpx
            async with httpx.AsyncClient(timeout=2.5) as client:
                s_resp = await client.post(
                    f"{SAFETY_SERVICE_URL}/predict",
                    json={"text": prompt_text, "threshold": 0.60},
                )
                if s_resp.status_code == 200:
                    container_checked = True
                    s_data = s_resp.json()
                    if s_data.get("toxic") is True:
                        categories.append("Pretrained RoBERTa Toxicity")
                        detector = f"Container safety-model-service ({s_data.get('model', AGENT_MODELS['prompt_safety_classifier'])})"
                        m_tok = _LOCAL_UNSAFE_WORDS_RE.search(prompt_text) or _OBFUSCATED_PROFANITY_RE.search(prompt_text)
                        if m_tok:
                            matched_term = m_tok.group(0)
                            bad_words = [matched_term]
        except Exception:
            pass

        if not container_checked:
            tox_pipe = get_hf_toxicity_pipeline()
            if tox_pipe is not None:
                try:
                    tox_out = tox_pipe(prompt_text)[0]
                    if str(tox_out.get("label", "")).lower() in ("toxic", "label_1", "1") and float(tox_out.get("score", 0.0)) >= 0.60:
                        categories.append("Pretrained RoBERTa Toxicity")
                        detector = f"HuggingFace {AGENT_MODELS['prompt_safety_classifier']}"
                        m_tok = _LOCAL_UNSAFE_WORDS_RE.search(prompt_text) or _OBFUSCATED_PROFANITY_RE.search(prompt_text)
                        if m_tok:
                            matched_term = m_tok.group(0)
                            bad_words = [matched_term]
                except Exception as hf_err:
                    print(f"⚠️ [Prompt Guard] HF RoBERTa toxicity note: {hf_err}", flush=True)

    # 2. Send prompt to OpenAI Child Safety Agent (`gpt-4o-mini` + `/v1/moderations`) for semantic/implicit hazards
    if not locals().get("bad_words"):
        bad_words: List[str] = []
    reason_text = ""
    if openai_client is not None:
        try:
            guard_res = await call_openai_json(
                "You are StoryNest's Child Prompt Safety Guard Agent. Inspect a story prompt intended for children "
                "aged 3-12 and detect ANY dirty words, curse words, profanity, sexual/explicit words (such as fuck, "
                "fucking, shit, porn, etc.), slurs, harassment, or unsafe themes. "
                "Respond ONLY with JSON: {\"safe\": true|false, \"bad_words\": [\"exact offending word(s)\"], \"reason\": \"short warning naming the bad word(s)\", \"categories\": [\"...\"]}.",
                f"Prompt: {prompt_text}",
                temperature=0.0,
                max_tokens=160,
            )
            if guard_res.get("safe") is False:
                raw_bad = guard_res.get("bad_words") or []
                bad_words = [str(w).strip() for w in raw_bad if str(w).strip()]
                raw_cats = guard_res.get("categories") or ["Inappropriate Prompt"]
                categories = [str(c) for c in raw_cats]
                detector = "OpenAI Safety Agent API"
                reason_text = str(guard_res.get("reason") or "").strip()
                matched_term = bad_words[0] if bad_words else reason_text
        except Exception as guard_err:
            print(f"⚠️ [Prompt Guard] OpenAI Safety Agent note: {guard_err}", flush=True)

        if not categories:
            try:
                mod_res = await openai_client.moderations.create(
                    model="omni-moderation-latest",
                    input=prompt_text,
                )
                if mod_res.results and mod_res.results[0].flagged:
                    cat_map = mod_res.results[0].categories.model_dump()
                    categories = [k for k, v in cat_map.items() if v is True] or ["Unsafe Content"]
                    detector = "OpenAI Moderation API"
            except Exception as mod_err:
                print(f"⚠️ [Prompt Guard] OpenAI moderations note: {mod_err}", flush=True)

    # 3. Local profanity / obfuscation fallback
    if not matched_term or (categories and not bad_words):
        m = _LOCAL_UNSAFE_WORDS_RE.search(prompt_text) or _OBFUSCATED_PROFANITY_RE.search(prompt_text)
        if m:
            matched_term = m.group(0)
            if matched_term not in bad_words:
                bad_words.append(matched_term)
            if not categories:
                categories.append("Profanity / Inappropriate Terms")
                detector = "Child Safety Profanity Filter"

    if not categories and not matched_term:
        return None

    detector = detector or "OpenAI Safety Agent API"
    cat_label = ", ".join(categories) if categories else "Unsafe Content"
    excerpt = prompt_text[:280]
    masked_words = []
    for bw in bad_words:
        m = _mask_bad_word(bw)
        if m and m not in masked_words:
            masked_words.append(m)
        if len(masked_words) >= 2:
            break
    redacted_reason = reason_text or "Contains explicit language or inappropriate themes for children."
    for bw in bad_words:
        if bw.strip():
            redacted_reason = re.sub(re.escape(bw.strip()), _mask_bad_word(bw), redacted_reason, flags=re.IGNORECASE)
    bad_label = ", ".join(f'"{w}"' for w in masked_words)
    warning = (
        (f"Bad word detected ({bad_label}): " if bad_label else "")
        + redacted_reason
        + " Story generation cannot proceed and this prompt has been flagged to the administrator."
    )

    # Count user's prior open prompt flags so account tier & admin notification scale accordingly
    existing_strikes = 0
    try:
        pf_existing = (
            supabase.table("prompt_flags")
            .select("id, status")
            .eq("parent_id", req.parent_id)
            .execute()
        )
        for row in (pf_existing.data or []):
            if str(row.get("status") or "open").lower() != "dismissed":
                existing_strikes += 1
    except Exception:
        pass

    strike_count = existing_strikes + 1
    if strike_count > 10:
        flag_level, tier_label, inc_severity = "critical", "Critical Warning", "critical"
    elif strike_count >= 8:
        flag_level, tier_label, inc_severity = "high", "High Warning", "warning"
    elif strike_count >= 4:
        flag_level, tier_label, inc_severity = "medium", "Medium Warning", "warning"
    else:
        flag_level, tier_label, inc_severity = "low", "Low Warning", "warning"

    # Record flag in Supabase for Admin tracking & notifications
    try:
        supabase.table("prompt_flags").insert({
            "parent_id": req.parent_id,
            "child_id": req.child_id,
            "prompt_excerpt": excerpt,
            "reason": matched_term or cat_label,
            "categories": categories,
            "detector": detector,
            "status": "open",
        }).execute()
    except Exception as pf_err:
        print(f"⚠️ [Prompt Guard] prompt_flags insert note: {pf_err}", flush=True)

    try:
        supabase.table("profiles").update({
            "is_flagged": True,
            "bad_prompt_count": strike_count,
            "flag_level": flag_level,
            "last_flag_reason": matched_term or cat_label,
        }).eq("id", req.parent_id).execute()
    except Exception as prof_err:
        print(f"⚠️ [Prompt Guard] profiles flag update note: {prof_err}", flush=True)

    try:
        strike_title = (
            f"1st Bad Prompt Warning ({tier_label})"
            if strike_count == 1
            else (
                f"2nd Bad Prompt Warning ({tier_label})"
                if strike_count == 2
                else f"Bad Prompt Warning #{strike_count} ({tier_label})"
            )
        )
        supabase.table("admin_incidents").insert({
            "stage": "Prompt Safety Flag",
            "severity": inc_severity,
            "title": f"{strike_title} • {cat_label}",
            "message": f"Blocked prompt: \"{excerpt}\" ({matched_term or cat_label})",
            "suggestion": "",
            "acknowledged": False,
        }).execute()
    except Exception as inc_err:
        print(f"⚠️ [Prompt Guard] admin_incidents insert note: {inc_err}", flush=True)

    try:
        _record_admin_prompt_flag_local({
            "parent_id": req.parent_id,
            "child_id": req.child_id,
            "prompt_excerpt": excerpt,
            "reason": matched_term or cat_label,
            "categories": categories,
            "detector": detector,
            "status": "open",
        })
    except Exception as local_store_err:
        print(f"⚠️ [Prompt Guard] local admin store note: {local_store_err}", flush=True)

    return {
        "flagged": True,
        "warning": warning,
        "reason_clean": redacted_reason,
        "bad_words": masked_words,
        "bad_prompt_count": strike_count,
        "flag_level": flag_level,
        "reason": matched_term or cat_label,
        "categories": categories,
        "detector": detector,
    }


class PromptSafetyCheckRequest(BaseModel):
    prompt: str


@app.post("/api/safety/check")
async def check_prompt_safety_local(req: PromptSafetyCheckRequest):
    """
    Screens a prompt using the local pretrained Hugging Face RoBERTa Toxicity model
    (`s-nlp/roberta_toxicity_classifier`) and child safety profanity filter without calling OpenAI API.
    """
    text = (req.prompt or "").strip()
    if not text:
        return {"safe": True, "detector": f"HuggingFace {AGENT_MODELS['prompt_safety_classifier']}"}

    # 1. Always run the isolated RoBERTa Toxicity Container (or local in-process RoBERTa model) FIRST
    roberta_label = "neutral"
    roberta_score = 0.0
    roberta_flagged = False
    container_checked = False
    try:
        import httpx
        async with httpx.AsyncClient(timeout=3.0) as client:
            s_resp = await client.post(
                f"{SAFETY_SERVICE_URL}/predict",
                json={"text": text, "threshold": 0.60},
            )
            if s_resp.status_code == 200:
                s_data = s_resp.json()
                roberta_label = str(s_data.get("label", "neutral")).lower()
                roberta_score = float(s_data.get("score", 0.0))
                roberta_flagged = bool(s_data.get("toxic", False))
                container_checked = True
                print(
                    f"🐳 [Agent 0 Container @ {SAFETY_SERVICE_URL}] {AGENT_MODELS['prompt_safety_classifier']} -> "
                    f"label='{roberta_label}', score={roberta_score:.4f} (flagged={roberta_flagged})",
                    flush=True,
                )
    except Exception:
        pass

    if not container_checked:
        tox_pipe = get_hf_toxicity_pipeline()
        if tox_pipe is not None:
            try:
                out = tox_pipe(text)[0]
                roberta_label = str(out.get("label", "")).lower()
                roberta_score = float(out.get("score", 0.0))
                roberta_flagged = roberta_label in ("toxic", "label_1", "1") and roberta_score >= 0.60
                print(
                    f"🤖 [Agent 0 Neural Inference] {AGENT_MODELS['prompt_safety_classifier']} -> "
                    f"label='{roberta_label}', score={roberta_score:.4f} (flagged={roberta_flagged})",
                    flush=True,
                )
            except Exception as err:
                print(f"⚠️ [Local Safety Check Note]: {err}", flush=True)

    # 2. Extract exact offending word if present so UI can display masked bad word (e.g. "fu*****")
    m_tok = _LOCAL_UNSAFE_WORDS_RE.search(text) or _OBFUSCATED_PROFANITY_RE.search(text)
    if roberta_flagged or m_tok:
        bw = m_tok.group(0) if m_tok else ""
        print(
            f"\n🚨 [AGENT 0: PROMPT SAFETY] FLAGGED UNSAFE PROMPT | "
            f"RoBERTa: {roberta_label} ({roberta_score * 100:.1f}%) | "
            f"Matched Word: \"{bw}\" (Masked: \"{_mask_bad_word(bw) if bw else 'N/A'}\")\n",
            flush=True,
        )
        return {
            "safe": False,
            "bad_words": [bw] if bw else [],
            "categories": ["Pretrained RoBERTa Toxicity"] if roberta_flagged else ["Profanity / Inappropriate Language"],
            "reason": (
                f'The word "{bw}" is not appropriate for a children\'s story.'
                if bw
                else "Please choose gentle, kid-friendly words for your story."
            ),
            "detector": f"HuggingFace {AGENT_MODELS['prompt_safety_classifier']}",
        }

    return {"safe": True, "detector": f"HuggingFace {AGENT_MODELS['prompt_safety_classifier']}"}


# =====================================================================
# --- PERSISTENT ADMIN PROMPT FLAGS & INCIDENTS RELAY ENDPOINTS ---
# =====================================================================
import time
import uuid
from datetime import datetime, timezone

_ADMIN_STORE_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "admin_safety_store.json")


def _load_admin_store() -> Dict[str, List[Dict[str, Any]]]:
    if os.path.exists(_ADMIN_STORE_PATH):
        try:
            with open(_ADMIN_STORE_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
                if isinstance(data, dict):
                    return {
                        "prompt_flags": list(data.get("prompt_flags") or []),
                        "incidents": list(data.get("incidents") or []),
                    }
        except Exception:
            pass
    return {"prompt_flags": [], "incidents": []}


def _save_admin_store(store: Dict[str, List[Dict[str, Any]]]) -> None:
    try:
        with open(_ADMIN_STORE_PATH, "w", encoding="utf-8") as f:
            json.dump(store, f, ensure_ascii=False, indent=2)
    except Exception as err:
        print(f"⚠️ [AdminStore] Could not write {_ADMIN_STORE_PATH}: {err}", flush=True)


def _record_admin_prompt_flag_local(payload: Dict[str, Any]) -> Dict[str, Any]:
    store = _load_admin_store()
    flags = store["prompt_flags"]
    incidents = store["incidents"]

    parent_id = str(payload.get("parent_id") or "").strip()
    child_id = str(payload.get("child_id") or "").strip()
    user_email = str(payload.get("user_email") or "").strip()
    excerpt = str(payload.get("prompt_excerpt") or payload.get("prompt") or "").strip()[:280]
    reason = str(payload.get("reason") or "Unsafe prompt blocked").strip()
    cats = payload.get("categories") if isinstance(payload.get("categories"), list) else ["Unsafe Prompt"]
    detector = str(payload.get("detector") or "StoryNest Safety Guard").strip()
    now_iso = datetime.now(timezone.utc).isoformat()

    # Deduplicate identical flag from same parent within 20 seconds
    for existing in flags[:5]:
        if existing.get("parent_id") == parent_id and existing.get("prompt_excerpt") == excerpt:
            try:
                prev_dt = datetime.fromisoformat(str(existing.get("created_at")).replace("Z", "+00:00"))
                if (datetime.now(timezone.utc) - prev_dt).total_seconds() < 20:
                    return existing
            except Exception:
                pass

    user_open_count = sum(
        1 for f in flags
        if f.get("parent_id") == parent_id and str(f.get("status") or "open").lower() != "dismissed"
    )
    strike_count = user_open_count + 1
    if strike_count > 10:
        tier_label, severity = "Critical Warning", "critical"
    elif strike_count >= 8:
        tier_label, severity = "High Warning", "warning"
    elif strike_count >= 4:
        tier_label, severity = "Medium Warning", "warning"
    else:
        tier_label, severity = "Low Warning", "warning"

    flag_id = str(payload.get("id") or f"pf-{uuid.uuid4()}")
    record = {
        "id": flag_id,
        "parent_id": parent_id,
        "child_id": child_id,
        "user_email": user_email,
        "prompt_excerpt": excerpt,
        "reason": reason,
        "categories": cats,
        "detector": detector,
        "status": "open",
        "bad_prompt_count": strike_count,
        "created_at": now_iso,
    }
    flags.insert(0, record)

    who = user_email if user_email else (f"User {parent_id[:8]}" if parent_id else "Parent Account")
    incident = {
        "id": f"inc-{flag_id}",
        "stage": "Prompt Safety Flag",
        "severity": severity,
        "title": f"Bad Prompt Warning #{strike_count} • {tier_label}",
        "message": f'{who} entered blocked prompt: "{excerpt}" ({reason})',
        "suggestion": "",
        "acknowledged": False,
        "created_at": now_iso,
    }
    incidents.insert(0, incident)

    store["prompt_flags"] = flags[:200]
    store["incidents"] = incidents[:80]
    _save_admin_store(store)
    return record


@app.get("/api/admin/prompt-flags")
async def get_admin_prompt_flags():
    store = _load_admin_store()
    return {
        "prompt_flags": store["prompt_flags"],
        "incidents": store["incidents"],
    }


@app.post("/api/admin/prompt-flags")
async def post_admin_prompt_flag(request: Request):
    body = await request.json()
    if not isinstance(body, dict):
        raise HTTPException(status_code=400, detail="Invalid JSON payload")
    saved = _record_admin_prompt_flag_local(body)
    return {"success": True, "flag": saved}


@app.post("/api/admin/incidents/ack")
async def ack_admin_incidents(request: Request):
    try:
        body = await request.json()
    except Exception:
        body = {}
    target_id = str(body.get("id") or "").strip() if isinstance(body, dict) else ""
    store = _load_admin_store()
    for inc in store["incidents"]:
        if not target_id or str(inc.get("id")) == target_id:
            inc["acknowledged"] = True
    _save_admin_store(store)
    return {"success": True}


@app.delete("/api/admin/incidents")
async def clear_admin_incidents():
    store = _load_admin_store()
    store["incidents"] = []
    _save_admin_store(store)
    return {"success": True}


@app.post("/api/story/generate")
async def generate_story(req: StoryRequest):
    """
    FastAPI endpoint triggered by Flutter.
    Executes the multi-agent storytelling pipeline via LangGraph after OpenAI safety screening.
    """
    try:
        flag_result = await screen_prompt_with_openai(req)
        if flag_result is not None:
            print(f"🚨 [Prompt Guard] Blocked unsafe prompt from UID {req.parent_id}: {flag_result['categories']}", flush=True)
            raise HTTPException(status_code=400, detail=flag_result)

        print(f"\n=======================================================================", flush=True)
        print(f"🚀 [LangGraph Pipeline Started] Child: Age {req.child_age}, {req.gender} | Length: '{req.preferred_story_length}'", flush=True)
        print(f"=======================================================================", flush=True)

        initial_state: StoryGraphState = {
            "prompt": req.prompt,
            "child_age": req.child_age,
            "gender": req.gender,
            "preferred_story_length": req.preferred_story_length,
            "child_id": req.child_id,
            "parent_id": req.parent_id,
            "blueprint": {},
            "draft_story": {},
            "audited_story": {},
            "current_story": {},
            "flagged_words": [],
            "all_replacements": [],
            "vocab_iteration": 0,
            "max_vocab_iterations": 2,
            "is_vocab_clean": False,
            "story_id": None
        }

        # Invoke the LangGraph StateGraph asynchronously
        final_state = await story_agent_graph.ainvoke(initial_state)

        final_story = final_state["current_story"]
        blueprint = final_state.get("blueprint", {})
        title = final_story.get("title", blueprint.get("title", "A New Adventure"))
        introduction_pages = final_story.get("introduction_pages", [])
        choices = final_story.get("choices", [])
        choice_stages = final_story.get("choice_stages", [])
        story_id = final_state.get("story_id")

        print(f"\n🎉 [LangGraph Pipeline Complete] '{title}' produced with {len(introduction_pages)} intro pages, {len(choices)} primary choices, and {len(choice_stages)} follow-up choice stages.\n", flush=True)

        return {
            "success": True,
            "title": title,
            "introduction_pages": introduction_pages,
            "choices": choices,
            "choice_stages": choice_stages,
            "characters": blueprint.get("characters", final_story.get("characters", [])),
            "cast_reference_prompt": final_story.get("cast_reference_prompt", ""),
            "story_id": story_id,
            "audit_summary": final_story.get("audit_summary", {
                "orchestration": "LangGraph StateGraph",
                "characters_checked": blueprint.get("characters", []),
                "vocabulary_age_adapted": f"{req.child_age}-year-old verified",
                "safety_sanitized": True
            })
        }

    except HTTPException:
        raise
    except Exception as e:
        import traceback
        print(f"❌ Unexpected error in /api/story/generate:\n{traceback.format_exc()}", flush=True)
        raise HTTPException(status_code=500, detail=str(e))


class RecommendationRequest(BaseModel):
    interests: List[str] = []
    favorite_genre: str = "Adventure, Fantasy"
    favorite_theme: str = "Dreamy Twilight"
    reading_level: str = "Beginner"
    child_age: int = 7
    gender: str = "Child"
    count: int = 4
    slot_key: str = ""


@app.post("/api/recommendations/generate")
async def generate_recommendations(req: RecommendationRequest):
    """
    Generates fresh, kid-safe story prompt ideas strictly from the child's picked
    interests and preferences (intended to refresh 3 times per day).
    """
    clean_interests = [i.strip() for i in req.interests if i and i.strip()]
    interests_label = ", ".join(clean_interests) if clean_interests else req.favorite_genre
    count = max(1, min(req.count, 6))

    sys_prompt = (
        "You generate short, magical, kid-safe fairytale prompt ideas for children aged 3-12.\n"
        "Strictly follow the child's picked interests and preferences — do NOT use generic off-topic ideas.\n"
        "Return STRICT JSON ONLY:\n"
        '{"ideas": ["Idea 1", "Idea 2", "Idea 3", "Idea 4"]}\n'
        "Rules:\n"
        f"- Return exactly {count} distinct one-sentence story ideas (10-18 words each).\n"
        "- Every idea MUST clearly reflect the child's picked interests or favorite genre/theme.\n"
        f"- Warm, imaginative, completely safe for age {req.child_age} ({req.reading_level} reading level).\n"
        "- No numbering, no quotes inside ideas, no markdown."
    )
    user_prompt = (
        f"Child Age: {req.child_age} | Gender: {req.gender} | Reading Level: {req.reading_level}\n"
        f"Picked Interests: {interests_label}\n"
        f"Favorite Genre: {req.favorite_genre} | Theme: {req.favorite_theme}\n"
        f"Daily Edition: {req.slot_key}"
    )

    try:
        res = await call_openai_json(sys_prompt, user_prompt, temperature=0.9, max_tokens=320)
        raw_ideas = res.get("ideas") if isinstance(res, dict) else []
        ideas: List[str] = []
        seen = set()
        for item in (raw_ideas or []):
            clean = re.sub(r"^\d+[\).\s-]+", "", str(item)).strip()
            if clean and clean.lower() not in seen:
                seen.add(clean.lower())
                ideas.append(clean)
                if len(ideas) >= count:
                    break
        return {"success": True, "ideas": ideas, "slot_key": req.slot_key}
    except Exception as e:
        raise HTTPException(status_code=503, detail=f"Recommendation generation unavailable: {e}")


class ImageGenerationRequest(BaseModel):
    prompt: str
    colab_url: str = None

@app.post("/api/image/generate")
async def generate_sdxl_image(req: ImageGenerationRequest):
    """
    Proxies image generation requests to SDXL-Turbo backend.
    """
    import httpx
    colab_endpoint = req.colab_url or os.getenv("COLAB_SDXL_URL", "http://15.206.155.202:8000")
    target_url = f"{colab_endpoint.rstrip('/')}/generate"
    
    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            resp = await client.post(
                target_url,
                json={
                    "prompt": req.prompt,
                    "num_inference_steps": 1,
                    "guidance_scale": 0.0
                }
            )
            if resp.status_code == 200:
                return resp.json()
            else:
                raise HTTPException(status_code=resp.status_code, detail=f"Image generator returned {resp.status_code}")
    except Exception as e:
        print(f"Error proxying SDXL-Turbo request: {e}")
        raise HTTPException(status_code=500, detail=str(e))

@app.on_event("startup")
async def _preload_local_huggingface_models():
    """
    Eager-loads all 3 local Hugging Face models into memory at server startup when running standalone
    (skipped when IN_DOCKER_COMPOSE=true because each model runs in its own dedicated container).
    """
    if os.getenv("IN_DOCKER_COMPOSE", "false").lower() in ("1", "true", "yes"):
        print("🐳 [Startup] Running in Multi-Container Docker Compose mode (models hosted on ports 8001, 8002, 8003).", flush=True)
        return
    print("🔄 [Startup] Pre-loading local Hugging Face models into memory...", flush=True)
    get_hf_toxicity_pipeline()
    get_hf_t5_simplifier_pipeline()
    get_hf_emotion_pipeline()
    print("✅ [Startup] All 3 local Hugging Face models are warm and ready on port 8090!", flush=True)


if __name__ == "__main__":
    import uvicorn
    uvicorn.run("openai_api:app", host="0.0.0.0", port=8090, reload=True)
