FROM python:3.11-slim

WORKDIR /app

ENV SAFETY_SERVICE_URL="http://safety-model-service:8001"
ENV VOCAB_SERVICE_URL="http://vocab-simplifier-service:8002"
ENV EMOTION_SERVICE_URL="http://emotion-model-service:8003"
ENV OLLAMA_SERVICE_URL="http://story-llm-service:11434"

ENV SAFETY_HF_MODEL="s-nlp/roberta_toxicity_classifier"
ENV AGENT1_MODEL="Qwen/Qwen2.5-7B-Instruct"
ENV AGENT2_MODEL="meta-llama/Llama-3.1-8B-Instruct"
ENV AGENT3_MODEL="google/gemma-2-2b-it"
ENV SIMPLIFIER_HF_MODEL="mrm8488/t5-small-finetuned-text-simplification"
ENV EMOTION_HF_MODEL="bhadresh-savani/distilbert-base-uncased-emotion"

RUN apt-get update && apt-get install -y --no-install-recommends curl && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir --extra-index-url https://download.pytorch.org/whl/cpu \
    "fastapi>=0.110.0" \
    "uvicorn[standard]>=0.29.0" \
    "pydantic>=2.6.0" \
    "openai>=1.30.0" \
    "supabase>=2.4.0" \
    "python-dotenv>=1.0.1" \
    "langgraph>=0.1.0" \
    "httpx>=0.27.0" \
    "wordfreq>=3.1.1" \
    torch \
    "transformers>=4.37.0,<5.0.0"

COPY openai_api.py .

EXPOSE 8090

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD curl -f http://127.0.0.1:8090/health || exit 1

CMD ["uvicorn", "openai_api:app", "--host", "0.0.0.0", "--port", "8090"]
