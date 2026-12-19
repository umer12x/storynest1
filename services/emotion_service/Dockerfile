FROM python:3.11-slim

WORKDIR /app
ENV HF_HOME=/app/models_cache

RUN apt-get update && apt-get install -y --no-install-recommends curl && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir --extra-index-url https://download.pytorch.org/whl/cpu \
    fastapi uvicorn[standard] pydantic torch "transformers>=4.37.0,<5.0.0" wordfreq

ENV EMOTION_HF_MODEL="bhadresh-savani/distilbert-base-uncased-emotion"

# Pre-bake ONLY the DistilBERT Emotion model into this container
RUN mkdir -p /app/models_cache && python -c "from transformers import pipeline; \
    pipeline('text-classification', model='bhadresh-savani/distilbert-base-uncased-emotion')"

COPY app.py .

EXPOSE 8003

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD curl -f http://127.0.0.1:8003/health || exit 1

CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8003"]
