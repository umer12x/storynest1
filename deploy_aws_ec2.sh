#!/usr/bin/env bash
# StoryNest Multi-Container Agentic AI — One-Command AWS EC2 Deployment Script
# Launches 5 isolated containers via Docker Compose:
#   1. safety-model-service     (Port 8001: s-nlp/roberta_toxicity_classifier)
#   2. vocab-simplifier-service (Port 8002: wordfreq + mrm8488/t5-small-finetuned-text-simplification)
#   3. emotion-model-service    (Port 8003: bhadresh-savani/distilbert-base-uncased-emotion)
#   4. story-llm-service        (Port 11434: Ollama open-weights generative LLM container)
#   5. langgraph-orchestrator   (Port 8090: FastAPI + LangGraph state machine gateway)
set -euo pipefail

echo "🚀 Installing Docker & Docker Compose on AWS EC2..."
sudo apt-get update -y
sudo apt-get install -y docker.io docker-compose-v2 curl

sudo systemctl enable docker
sudo systemctl start docker

echo "🧹 Pruning old Docker build cache to keep 8GB EBS volume clean..."
sudo docker system prune -af || true
sudo docker builder prune -af || true

echo "📦 Building shared StoryNest model runtime image once (fits easily in 8GB EBS)..."
sudo docker build -t storynest-model-runtime:latest .
sudo docker builder prune -af || true

echo "🚀 Launching all 4 isolated model containers via docker-compose.yml..."
sudo docker compose up -d safety-model-service vocab-simplifier-service emotion-model-service langgraph-orchestrator

echo "✅ All model containers launched! Checking running containers & disk space:"
sudo docker compose ps
df -h /
echo "🌐 Orchestrator Health URL: http://$(curl -s ifconfig.me):8090/health"
