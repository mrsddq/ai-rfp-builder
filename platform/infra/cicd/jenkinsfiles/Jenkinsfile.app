// Jenkinsfile.app - Multi-stage CI/CD pipeline for FastAPI application
// Supports dev/uat/prod environments with quality gates and manual approval

@Library('shared-library') _

pipeline {
    agent {
        kubernetes {
            label 'mlops-app-builder'
            yamlFile 'cicd/jenkins-agents/kaniko-agent.yaml'
        }
    }

    environment {
        APP_NAME            = 'mlops-platform-app'
        AWS_REGION          = 'ap-south-1'
        ECR_REGISTRY        = "${env.AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
        ECR_REPOSITORY      = "${ECR_REGISTRY}/${APP_NAME}"
        HELM_CHART_PATH     = 'helm/mlops-app'
        COVERAGE_THRESHOLD  = '80'
        TRIVY_SEVERITY      = 'CRITICAL,HIGH'
        SEMGREP_RULES       = 'p/python p/owasp-top-ten p/security-audit'
    }

    options {
        timeout(time: 45, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '20'))
        timestamps()
        ansiColor('xterm')
    }

    parameters {
        choice(name: 'ENVIRONMENT', choices: ['dev', 'uat', 'prod'], description: 'Target deployment environment')
        string(name: 'IMAGE_TAG', defaultValue: '', description: 'Override image tag (default: git SHA)')
        booleanParam(name: 'SKIP_TESTS', defaultValue: false, description: 'Skip test stage (emergency deployments only)')
    }

    stages {
        stage('Checkout & Setup') {
            steps {
                checkout scm
                script {
                    env.GIT_COMMIT_SHORT = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    env.IMAGE_TAG = params.IMAGE_TAG ?: "${env.GIT_COMMIT_SHORT}-${env.BUILD_NUMBER}"
                    env.FULL_IMAGE = "${ECR_REPOSITORY}:${env.IMAGE_TAG}"
                    currentBuild.displayName = "#${env.BUILD_NUMBER} - ${env.IMAGE_TAG} (${params.ENVIRONMENT})"
                }
            }
        }

        stage('Lint') {
            steps {
                container('python') {
                    sh '''
                        pip install ruff --quiet
                        mkdir -p reports
                        ruff check . --output-format=junit > reports/ruff-report.xml || true
                        ruff check . --exit-non-zero-on-fix
                    '''
                }
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'reports/ruff-report.xml'
                }
            }
        }

        stage('Unit Tests') {
            when {
                expression { !params.SKIP_TESTS }
            }
            steps {
                container('python') {
                    sh '''
                        pip install -r requirements.txt -r requirements-dev.txt --quiet
                        mkdir -p reports
                        pytest tests/unit \
                            --junitxml=reports/pytest-report.xml \
                            --cov=app \
                            --cov-report=xml:reports/coverage.xml \
                            --cov-report=html:reports/coverage-html \
                            --cov-fail-under=${COVERAGE_THRESHOLD} \
                            -v --tb=short
                    '''
                }
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'reports/pytest-report.xml'
                    publishHTML(target: [
                        reportDir: 'reports/coverage-html',
                        reportFiles: 'index.html',
                        reportName: 'Coverage Report'
                    ])
                    cobertura coberturaReportFile: 'reports/coverage.xml'
                }
            }
        }

        stage('Security Scans') {
            parallel {
                stage('SAST - Semgrep') {
                    steps {
                        container('semgrep') {
                            sh """
                                mkdir -p reports
                                semgrep scan \
                                    --config=${SEMGREP_RULES} \
                                    --json --output=reports/semgrep-report.json \
                                    --severity=ERROR \
                                    --error \
                                    .
                            """
                        }
                    }
                    post {
                        always {
                            archiveArtifacts artifacts: 'reports/semgrep-report.json', allowEmptyArchive: true
                        }
                    }
                }

                stage('Secret Scan - Gitleaks') {
                    steps {
                        container('gitleaks') {
                            sh '''
                                mkdir -p reports
                                gitleaks detect \
                                    --source=. \
                                    --report-path=reports/gitleaks-report.json \
                                    --report-format=json \
                                    --exit-code=1 \
                                    --verbose
                            '''
                        }
                    }
                    post {
                        always {
                            archiveArtifacts artifacts: 'reports/gitleaks-report.json', allowEmptyArchive: true
                        }
                    }
                }
            }
        }

        stage('Docker Build') {
            steps {
                container('kaniko') {
                    sh """
                        /kaniko/executor \
                            --context=\${WORKSPACE} \
                            --dockerfile=cicd/docker/Dockerfile.app \
                            --destination=${FULL_IMAGE} \
                            --cache=true \
                            --cache-repo=${ECR_REPOSITORY}/cache \
                            --snapshot-mode=redo \
                            --build-arg=BUILD_DATE=\$(date -u +%Y-%m-%dT%H:%M:%SZ) \
                            --build-arg=GIT_COMMIT=${env.GIT_COMMIT_SHORT} \
                            --build-arg=VERSION=${env.IMAGE_TAG}
                    """
                }
            }
        }

        stage('Container Scan - Trivy') {
            steps {
                container('trivy') {
                    sh """
                        mkdir -p reports
                        trivy image \
                            --severity ${TRIVY_SEVERITY} \
                            --exit-code 1 \
                            --no-progress \
                            --format json \
                            --output reports/trivy-report.json \
                            ${FULL_IMAGE}

                        trivy image \
                            --severity ${TRIVY_SEVERITY} \
                            --no-progress \
                            --format table \
                            ${FULL_IMAGE}
                    """
                }
            }
            post {
                always {
                    archiveArtifacts artifacts: 'reports/trivy-report.json', allowEmptyArchive: true
                }
            }
        }

        stage('Deploy to Dev') {
            when {
                expression { params.ENVIRONMENT in ['dev', 'uat', 'prod'] }
            }
            steps {
                container('helm') {
                    withCredentials([file(credentialsId: 'kubeconfig-dev', variable: 'KUBECONFIG')]) {
                        sh """
                            helm upgrade --install ${APP_NAME} ${HELM_CHART_PATH} \
                                --namespace mlops-dev \
                                --values ${HELM_CHART_PATH}/values-dev.yaml \
                                --set image.repository=${ECR_REPOSITORY} \
                                --set image.tag=${env.IMAGE_TAG} \
                                --set deployment.annotations.deployedBy=jenkins \
                                --set deployment.annotations.buildNumber=${env.BUILD_NUMBER} \
                                --wait --timeout=300s \
                                --atomic
                        """
                    }
                }
            }
            post {
                success {
                    slackSend(
                        channel: '#mlops-deployments',
                        color: 'good',
                        message: "Deployed ${APP_NAME}:${env.IMAGE_TAG} to DEV"
                    )
                }
            }
        }

        stage('Integration Tests') {
            when {
                expression { params.ENVIRONMENT in ['dev', 'uat', 'prod'] }
            }
            steps {
                container('python') {
                    sh '''
                        pip install -r requirements-dev.txt --quiet
                        pytest tests/integration \
                            --junitxml=reports/integration-report.xml \
                            -v --tb=short \
                            --base-url=http://mlops-app.mlops-dev.svc.cluster.local:8000
                    '''
                }
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'reports/integration-report.xml'
                }
            }
        }

        stage('Deploy to UAT') {
            when {
                expression { params.ENVIRONMENT in ['uat', 'prod'] }
            }
            steps {
                container('helm') {
                    withCredentials([file(credentialsId: 'kubeconfig-uat', variable: 'KUBECONFIG')]) {
                        sh """
                            helm upgrade --install ${APP_NAME} ${HELM_CHART_PATH} \
                                --namespace mlops-uat \
                                --values ${HELM_CHART_PATH}/values-uat.yaml \
                                --set image.repository=${ECR_REPOSITORY} \
                                --set image.tag=${env.IMAGE_TAG} \
                                --set deployment.annotations.deployedBy=jenkins \
                                --set deployment.annotations.buildNumber=${env.BUILD_NUMBER} \
                                --wait --timeout=300s \
                                --atomic
                        """
                    }
                }
            }
            post {
                success {
                    slackSend(
                        channel: '#mlops-deployments',
                        color: 'good',
                        message: "Deployed ${APP_NAME}:${env.IMAGE_TAG} to UAT"
                    )
                }
            }
        }

        stage('Approval - Production') {
            when {
                expression { params.ENVIRONMENT == 'prod' }
            }
            steps {
                script {
                    def approval = input(
                        message: "Deploy ${APP_NAME}:${env.IMAGE_TAG} to PRODUCTION?",
                        submitter: 'mlops-approvers',
                        submitterParameter: 'approver',
                        parameters: [
                            string(name: 'CHANGE_TICKET', defaultValue: '', description: 'Change management ticket ID (required)'),
                            booleanParam(name: 'CONFIRM_ROLLBACK_PLAN', defaultValue: false, description: 'Confirm rollback plan is documented')
                        ]
                    )
                    env.CHANGE_TICKET = approval.CHANGE_TICKET
                    env.APPROVED_BY = approval.approver
                    if (!approval.CONFIRM_ROLLBACK_PLAN) {
                        error('Rollback plan confirmation is required for production deployments')
                    }
                }
            }
        }

        stage('Deploy to Production') {
            when {
                expression { params.ENVIRONMENT == 'prod' }
            }
            steps {
                container('helm') {
                    withCredentials([file(credentialsId: 'kubeconfig-prod', variable: 'KUBECONFIG')]) {
                        sh """
                            helm upgrade --install ${APP_NAME} ${HELM_CHART_PATH} \
                                --namespace mlops-prod \
                                --values ${HELM_CHART_PATH}/values-prod.yaml \
                                --set image.repository=${ECR_REPOSITORY} \
                                --set image.tag=${env.IMAGE_TAG} \
                                --set deployment.annotations.deployedBy=jenkins \
                                --set deployment.annotations.buildNumber=${env.BUILD_NUMBER} \
                                --set deployment.annotations.changeTicket=${env.CHANGE_TICKET} \
                                --set deployment.annotations.approvedBy=${env.APPROVED_BY} \
                                --wait --timeout=600s \
                                --atomic
                        """
                    }
                }
            }
            post {
                success {
                    slackSend(
                        channel: '#mlops-deployments',
                        color: 'good',
                        message: "PRODUCTION: Deployed ${APP_NAME}:${env.IMAGE_TAG} | Approved: ${env.APPROVED_BY} | Ticket: ${env.CHANGE_TICKET}"
                    )
                }
                failure {
                    slackSend(
                        channel: '#mlops-alerts',
                        color: 'danger',
                        message: "PRODUCTION DEPLOY FAILED: ${APP_NAME}:${env.IMAGE_TAG} - Rolling back"
                    )
                }
            }
        }

        stage('Post-Deploy Validation') {
            when {
                expression { params.ENVIRONMENT == 'prod' }
            }
            steps {
                container('python') {
                    sh '''
                        pip install requests --quiet
                        python scripts/smoke-test.py \
                            --url=https://api.mlops.meity.gov.in \
                            --timeout=60 \
                            --retries=3
                    '''
                }
            }
        }
    }

    post {
        always {
            cleanWs()
        }
        failure {
            slackSend(
                channel: '#mlops-alerts',
                color: 'danger',
                message: "Pipeline FAILED: ${env.JOB_NAME} #${env.BUILD_NUMBER} (${params.ENVIRONMENT}) - ${env.BUILD_URL}"
            )
        }
    }
}
