# Makefile for Movie Sentiment Analysis Project

.PHONY: help install test lint format build deploy clean docker-build docker-run docker-compose-up docker-compose-down validate

# Default target
help:
	@echo "Available targets:"
	@echo "  install          - Install dependencies"
	@echo "  install-dev      - Install development dependencies"
	@echo "  test             - Run all tests"
	@echo "  test-coverage    - Run tests with coverage"
	@echo "  lint             - Run linting checks"
	@echo "  format           - Format code with Black"
	@echo "  format-check     - Check code formatting"
	@echo "  type-check       - Run type checking with MyPy"
	@echo "  security-check   - Run security checks"
	@echo "  build            - Build Docker image"
	@echo "  build-dev        - Build development Docker image"
	@echo "  run              - Run application locally"
	@echo "  run-dev          - Run development environment"
	@echo "  docker-up        - Start Docker Compose services"
	@echo "  docker-down      - Stop Docker Compose services"
	@echo "  docker-logs      - View Docker Compose logs"
	@echo "  deploy           - Deploy to AWS"
	@echo "  destroy          - Destroy AWS infrastructure"
	@echo "  tf-init          - Initialize Terraform"
	@echo "  tf-plan          - Run Terraform plan"
	@echo "  tf-apply         - Apply Terraform changes"
	@echo "  tf-destroy       - Destroy Terraform infrastructure"
	@echo "  clean            - Clean up generated files"
	@echo "  setup-local      - Setup local development environment"
	@echo "  health-check     - Run health check"
	@echo "  backup           - Create backup"
	@echo "  docs             - Generate documentation"
	@echo "  validate         - Validate all configurations"
	@echo "  validate-fix     - Validate and fix configurations"
	@echo "  test-deploy      - Test deployment"
	@echo "  ci-test          - Run all CI tests"

# Installation
install:
	pip install -r requirements.txt

install-dev: install
	pip install -r requirements-dev.txt

# Testing
test:
	pytest tests/ -v

test-coverage:
	pytest tests/ -v --cov=src --cov=inference --cov-report=html --cov-report=term

# Code Quality
lint:
	flake8 src/ inference/ tests/ --max-line-length=100 --extend-ignore=E203

format:
	black src/ inference/ tests/

format-check:
	black --check --diff src/ inference/ tests/

type-check:
	mypy src/ inference/ --ignore-missing-imports

security-check:
	bandit -r src/ inference/ -f json -o bandit-report.json || true
	safety check -r requirements.txt || true

# Docker Operations
build: docker-build

docker-build:
	docker build --target production -t sentiment-analysis:latest .

docker-build-dev:
	docker build -f Dockerfile.dev -t sentiment-analysis:dev .

docker-run:
	docker run -p 8000:8000 -e PORT=8000 sentiment-analysis:latest

docker-up:
	docker-compose up -d

docker-down:
	docker-compose down

docker-logs:
	docker-compose logs -f

docker-dev-up:
	docker-compose -f docker-compose.dev.yml up -d

docker-dev-down:
	docker-compose -f docker-compose.dev.yml down

# Application
run:
	cd inference && uvicorn api:app --host 0.0.0.0 --port 8000 --reload

run-dev:
	./scripts/setup-local.sh

# Terraform
tf-init:
	cd infrastructure/terraform && terraform init

tf-plan:
	cd infrastructure/terraform && terraform plan

tf-apply:
	cd infrastructure/terraform && terraform apply

tf-destroy:
	cd infrastructure/terraform && terraform destroy

# Deployment
deploy:
	./scripts/deploy.sh deploy -e $(ENV)

deploy-dev:
	./scripts/deploy.sh deploy -e dev

deploy-prod:
	./scripts/deploy.sh deploy -e prod

destroy:
	./scripts/deploy.sh destroy -e $(ENV)

# Utilities
setup-local:
	./scripts/setup-local.sh

health-check:
	./scripts/health-check.sh

backup:
	./scripts/backup.sh create

clean:
	find . -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
	find . -type f -name "*.pyc" -delete
	find . -type f -name "*.pyo" -delete
	find . -type f -name ".coverage" -delete
	rm -rf htmlcov/
	rm -rf .pytest_cache/
	rm -rf .mypy_cache/
	rm -rf build/
	rm -rf dist/
	rm -rf *.egg-info/
	rm -f bandit-report.json

docs:
	@echo "Documentation available in docs/ directory"
	@ls -la docs/

# Validation and Testing
validate:
	@echo "Validating configurations..."
	@python scripts/validate-config.py

validate-fix:
	@echo "Validating and fixing configurations..."
	@terraform fmt -recursive infrastructure/terraform || true
	@black src/ inference/ tests/ || true

validate-docker:
	@echo "Validating Docker configuration..."
	@docker build --target production -t sentiment-analysis:validate .
	@docker rmi sentiment-analysis:validate

validate-terraform:
	@echo "Validating Terraform configuration..."
	@cd infrastructure/terraform && terraform fmt -check -recursive
	@cd infrastructure/terraform && terraform validate

test-deploy:
	@echo "Testing deployment..."
	@python scripts/test-deployment.py

test-deploy-local:
	@echo "Testing local deployment..."
	@python scripts/test-deployment.py http://localhost:8000

# CI/CD targets for GitHub Actions
ci-test: lint format-check type-check test-coverage security-check validate

ci-build: docker-build

ci-deploy-test: deploy-dev test-deploy

# Environment variables
export PYTHONPATH := $(shell pwd):$(PYTHONPATH)
export PYTHONDONTWRITEBYTECODE := 1
export PYTHONUNBUFFERED := 1
