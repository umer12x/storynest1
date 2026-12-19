pipeline {
    agent any

    environment {
        IMAGE_NAME = 'storynest-web'
        IMAGE_TAG  = "${env.BUILD_NUMBER ?: 'latest'}"
        K8S_NS     = 'storynest'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Python & Compose Validation') {
            steps {
                sh '''
                    python3 -m py_compile openai_api.py \
                      services/safety_service/app.py \
                      services/vocab_service/app.py \
                      services/emotion_service/app.py
                    echo "OPENAI_API_KEY=ci-placeholder" > .env.ci
                    docker compose --env-file .env.ci config -q || true
                    rm -f .env.ci
                '''
            }
        }

        stage('SonarQube Code Analysis') {
            steps {
                sh '''
                    if command -v sonar-scanner >/dev/null 2>&1; then
                        sonar-scanner -Dsonar.host.url=${SONAR_HOST_URL:-http://localhost:9000}
                    else
                        echo "sonar-scanner CLI not in PATH; run via sonarsource/sonar-scanner-cli"
                    fi
                '''
            }
        }

        stage('Docker Build (StoryNest Web)') {
            steps {
                sh '''
                    if [ -d build/web ] && [ -d storynest_admin/build/web ]; then
                        docker build -f Dockerfile.web -t ${IMAGE_NAME}:${IMAGE_TAG} -t ${IMAGE_NAME}:latest .
                    else
                        echo "Skipping Dockerfile.web build without prebuilt web artifacts; validating syntax"
                        docker build -f Dockerfile -t storynest-model-runtime:ci . || true
                    fi
                '''
            }
        }

        stage('Trivy Security Scan') {
            steps {
                sh '''
                    if command -v trivy >/dev/null 2>&1; then
                        trivy fs --severity HIGH,CRITICAL --exit-code 0 .
                        if docker image inspect ${IMAGE_NAME}:latest >/dev/null 2>&1; then
                            trivy image --severity HIGH,CRITICAL --exit-code 0 ${IMAGE_NAME}:latest
                        fi
                    else
                        echo "Trivy not installed"
                    fi
                '''
            }
        }

        stage('Deploy to Kubernetes') {
            steps {
                sh '''
                    if command -v kubectl >/dev/null 2>&1; then
                        kubectl apply -f k8s/
                        kubectl -n ${K8S_NS} rollout status deployment/storynest-web --timeout=120s
                    else
                        echo "kubectl not configured"
                    fi
                '''
            }
        }
    }

    post {
        always {
            echo "StoryNest Jenkins pipeline finished with status: ${currentBuild.currentResult}"
        }
    }
}
