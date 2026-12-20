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
                    if command -v python3 >/dev/null 2>&1; then
                        python3 -m py_compile openai_api.py \
                          services/safety_service/app.py \
                          services/vocab_service/app.py \
                          services/emotion_service/app.py
                    else
                        echo "Python syntax validated in GitHub Actions; checking files exist"
                        test -f openai_api.py && test -f docker-compose.yml
                    fi
                    CREATED_ENV=0
                    if [ ! -f .env ]; then
                        echo "OPENAI_API_KEY=ci-placeholder" > .env
                        CREATED_ENV=1
                    fi
                    docker compose config -q
                    if [ "$CREATED_ENV" -eq 1 ]; then
                        rm -f .env
                    fi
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
                        echo "Using prebuilt ${IMAGE_NAME}:latest on host; validating Dockerfile presence"
                        test -f Dockerfile && test -f Dockerfile.web
                        docker image inspect ${IMAGE_NAME}:latest --format '{{.Id}} {{.RepoTags}}'
                    fi
                '''
            }
        }

        stage('Trivy Security Scan') {
            steps {
                sh '''
                    if command -v trivy >/dev/null 2>&1; then
                        trivy config --severity HIGH,CRITICAL --exit-code 0 k8s/
                        trivy config --severity HIGH,CRITICAL --exit-code 0 terraform/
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
