param(
    [string]$ProjectDir = "d:\project"
)

$ErrorActionPreference = "Stop"

Write-Host "=== 1. Trivy IaC Misconfiguration Scans (MEDIUM, HIGH, CRITICAL) ===" -ForegroundColor Cyan
foreach ($target in @("k8s", "terraform", "Dockerfile", "Dockerfile.web")) {
    Write-Host "`n--- config: $target ---" -ForegroundColor Yellow
    docker run --rm `
        -v "${ProjectDir}:/workspace" `
        -v "trivy_cache:/root/.cache/" `
        aquasec/trivy:latest config --severity MEDIUM,HIGH,CRITICAL "/workspace/$target"
}

Write-Host "`n=== 2. Trivy Dependency Vulnerability Scans (HIGH, CRITICAL) ===" -ForegroundColor Cyan
foreach ($target in @("pubspec.lock", "storynest_admin/pubspec.lock", "requirements.txt")) {
    Write-Host "`n--- fs vuln: $target ---" -ForegroundColor Yellow
    docker run --rm `
        -v "${ProjectDir}:/workspace" `
        -v "trivy_cache:/root/.cache/" `
        aquasec/trivy:latest fs --scanners vuln --severity HIGH,CRITICAL "/workspace/$target"
}

Write-Host "`n=== 3. Trivy Secret Scans (Source & DevOps Configs) ===" -ForegroundColor Cyan
foreach ($target in @("k8s", "terraform", "ansible", "monitoring", "services", "openai_api.py")) {
    Write-Host "`n--- fs secret: $target ---" -ForegroundColor Yellow
    docker run --rm `
        -v "${ProjectDir}:/workspace" `
        -v "trivy_cache:/root/.cache/" `
        aquasec/trivy:latest fs --scanners secret "/workspace/$target"
}
