# Movie Sentiment Analysis - DevOps Documentation

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────┐
│                              Internet                                    │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│                         Application Load Balancer                        │
│                    (HTTP/HTTPS termination, routing)                     │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                    ┌───────────────┼───────────────┐
                    ▼               ▼               ▼
            ┌───────────┐   ┌───────────┐   ┌───────────┐
            │  ECS Task │   │  ECS Task │   │  ECS Task │
            │ Container │   │ Container │   │ Container │
            └───────────┘   └───────────┘   └───────────┘
                    │               │               │
                    └───────────────┼───────────────┘
                                    ▼
┌─────────────────────────────────────────────────────────────────────────┐
│                          Shared Services                                 │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐   │
│  │   S3 Bucket │  │  CloudWatch │  │    ECR      │  │   MLflow    │   │
│  │   (Models)  │  │    Logs     │  │  (Images)   │  │  (Optional) │   │
│  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘   │
└─────────────────────────────────────────────────────────────────────────┘
```

## Technology Stack

| Component | Technology | Purpose |
|-----------|------------|---------|
| Container Runtime | Docker | Application containerization |
| Orchestration | AWS ECS Fargate | Container orchestration |
| CI/CD | GitHub Actions | Automated build and deployment |
| Infrastructure | Terraform | Infrastructure as Code |
| Registry | GitHub Container Registry | Docker image storage |
| Monitoring | CloudWatch | Logging and metrics |
| Model Storage | S3 | Trained model artifacts |

## Directory Structure

```
movie-sentiment-analysis/
├── .github/
│   └── workflows/
│       └── ci-cd.yml          # CI/CD pipeline configuration
├── terraform/
│   ├── main.tf                # Terraform provider configuration
│   ├── variables.tf           # Input variables
│   ├── network.tf             # VPC and networking
│   ├── ecs.tf                 # ECS cluster and services
│   ├── loadbalancer.tf        # ALB configuration
│   ├── monitoring.tf          # CloudWatch and S3
│   └── outputs.tf             # Output values
├── scripts/
│   ├── deploy.sh              # Linux/Mac deployment script
│   └── deploy.ps1             # Windows deployment script
├── src/
│   └── train_baseline.py      # Training script
├── notebooks/
│   └── 1.0-eda-baseline.ipynb # Jupyter notebooks
├── Dockerfile                 # Production container
├── Dockerfile.dev             # Development container
├── docker-compose.yml         # Local development environment
├── docker-compose.prod.yml    # Production environment
├── .dockerignore              # Docker build exclusions
├── .env.example               # Environment variables template
└── requirements.txt           # Python dependencies
```

## Deployment Environments

### Development (Local)

```bash
# Start local development environment
./scripts/deploy.sh deploy-local

# Or on Windows
.\scripts\deploy.ps1 -Command deploy-local
```

Services available:
- Jupyter Notebook: http://localhost:8888
- MLflow UI: http://localhost:5000

### Staging

```bash
# Deploy to staging
./scripts/deploy.sh deploy-staging
```

### Production

```bash
# Deploy to production (requires confirmation)
./scripts/deploy.sh deploy-production
```

## CI/CD Pipeline

### Pipeline Stages

```
┌─────────────┐   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐
│    Lint     │──▶│    Test     │──▶│    Build    │──▶│   Security  │
│  (Ruff,     │   │  (pytest)   │   │  (Docker)   │   │   (Trivy)   │
│  Black)     │   │             │   │             │   │             │
└─────────────┘   └─────────────┘   └─────────────┘   └─────────────┘
                                                              │
                    ┌─────────────────────────────────────────┘
                    │
        ┌───────────┴───────────┐
        ▼                       ▼
┌───────────────┐       ┌───────────────┐
│    Staging    │       │  Production   │
│   (develop)   │       │    (main)     │
└───────────────┘       └───────────────┘
```

### Trigger Conditions

| Event | Branch | Actions |
|-------|--------|---------|
| Push | main | Build, Test, Deploy to Production |
| Push | develop | Build, Test, Deploy to Staging |
| Pull Request | main, develop | Lint, Test |
| Manual | any | All stages |

## Infrastructure Management

### Initialize Terraform

```bash
cd terraform
terraform init
```

### Plan Changes

```bash
terraform plan -var="environment=dev"
```

### Apply Changes

```bash
terraform apply -var="environment=dev"
```

### Destroy Infrastructure

```bash
terraform destroy -var="environment=dev"
```

### Environment-Specific Deployments

```bash
# Development
terraform apply -var="environment=dev" -var="desired_count=1"

# Staging
terraform apply -var="environment=staging" -var="desired_count=2"

# Production
terraform apply -var="environment=production" -var="desired_count=3"
```

## Configuration Management

### Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `LOG_LEVEL` | Logging level | INFO |
| `ENVIRONMENT` | Environment name | development |
| `DOCKER_REGISTRY` | Container registry | ghcr.io |
| `IMAGE_NAME` | Image name | movie-sentiment-analysis |
| `IMAGE_TAG` | Image tag | latest |
| `AWS_REGION` | AWS region | us-east-1 |

### Secrets Management

Store sensitive information in GitHub Secrets:

- `GITHUB_TOKEN`: Automatically provided by GitHub
- `AWS_ACCESS_KEY_ID`: AWS access key
- `AWS_SECRET_ACCESS_KEY`: AWS secret key

## Monitoring and Logging

### CloudWatch Metrics

- CPU Utilization
- Memory Utilization
- Request Count
- Response Time

### CloudWatch Alarms

- High CPU (>80%)
- High Memory (>80%)

### Log Groups

```
/ecs/movie-sentiment-dev
/ecs/movie-sentiment-staging
/ecs/movie-sentiment-production
```

## Security Considerations

### Container Security

- Minimal base image (python:3.11-slim)
- Non-root user execution
- Multi-stage build to reduce attack surface
- Regular security scanning with Trivy

### Network Security

- Private subnets for ECS tasks
- Security groups with least privilege
- ALB in public subnets only

### Data Security

- S3 bucket encryption enabled
- Versioning enabled for model artifacts
- IAM roles for service accounts

## Troubleshooting

### Common Issues

#### Container Fails to Start

```bash
# Check logs
docker-compose logs training

# Check container status
docker ps -a
```

#### Model Training Fails

```bash
# Verify data exists
ls -la data/

# Check Python environment
docker-compose run --rm training python -c "import sklearn; print(sklearn.__version__)"
```

#### Terraform State Issues

```bash
# Refresh state
terraform refresh

# Force unlock
terraform force-unlock <LOCK_ID>
```

### Health Checks

```bash
# Check ALB health
curl http://<ALB-DNS>/health

# Check ECS service health
aws ecs describe-services --cluster <cluster-name> --services <service-name>
```

## Maintenance

### Update Dependencies

```bash
# Update Python packages
pip install --upgrade -r requirements.txt

# Rebuild container
./scripts/deploy.sh build prod
```

### Backup and Recovery

Models are stored in S3 with versioning enabled:

```bash
# List model versions
aws s3 ls s3://<bucket-name>/models/

# Restore previous version
aws s3api get-object --bucket <bucket-name> --key models/baseline_model.joblib --version-id <version-id> restored_model.joblib
```

### Scaling

Adjust `desired_count` variable in Terraform:

```bash
terraform apply -var="desired_count=5"
```

## Cost Optimization

| Resource | Optimization Strategy |
|----------|----------------------|
| ECS Tasks | Use Fargate Spot for non-production |
| ALB | Use single ALB with path-based routing |
| CloudWatch | Adjust retention periods |
| S3 | Use lifecycle policies |

## Support

For issues and questions:

1. Check the troubleshooting section above
2. Review CloudWatch logs
3. Open an issue in the repository
