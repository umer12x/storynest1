#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="${1:-$HOME/storynest1}"
cd "$PROJECT_DIR"

echo "=== Trivy Version ==="
trivy --version

echo "=== 1. Trivy IaC Misconfiguration Scans (MEDIUM, HIGH, CRITICAL) ==="
for target in k8s terraform Dockerfile Dockerfile.web; do
  echo ""
  echo "--- config: $target ---"
  trivy config --severity MEDIUM,HIGH,CRITICAL "$PROJECT_DIR/$target"
done

echo ""
echo "=== 2. Trivy Dependency Vulnerability Scans (HIGH, CRITICAL) ==="
for target in pubspec.lock storynest_admin/pubspec.lock; do
  echo ""
  echo "--- fs vuln: $target ---"
  trivy fs --scanners vuln --severity HIGH,CRITICAL "$PROJECT_DIR/$target"
done

echo ""
echo "=== 3. Trivy Secret Scans (Source & DevOps Configs) ==="
for target in k8s terraform ansible monitoring services openai_api.py; do
  echo ""
  echo "--- fs secret: $target ---"
  trivy fs --scanners secret "$PROJECT_DIR/$target"
done

if docker image inspect storynest-web:latest >/dev/null 2>&1; then
  echo ""
  echo "=== 4. Trivy Docker Image Vulnerability Scan (storynest-web:latest) ==="
  trivy image --severity HIGH,CRITICAL storynest-web:latest
fi
