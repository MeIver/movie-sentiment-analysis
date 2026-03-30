# Operations Guide

## Daily Operations

### Health Check Routine

```bash
# Check service status
docker-compose ps

# Check container health
docker inspect --format='{{.State.Health.Status}}' <container-id>

# View recent logs
docker-compose logs --tail=100
```

### Resource Monitoring

```bash
# Docker resource usage
docker stats

# Disk usage
docker system df

# Container resource limits
docker inspect --format='{{.HostConfig.Memory}}' <container-id>
```

## Deployment Procedures

### Pre-Deployment Checklist

- [ ] All tests passing
- [ ] Code reviewed and approved
- [ ] Changelog updated
- [ ] Environment variables configured
- [ ] Backup completed (for production)

### Deployment Steps

1. **Build and Test**
   ```bash
   ./scripts/deploy.sh build prod
   ```

2. **Push to Registry**
   ```bash
   ./scripts/deploy.sh push ghcr.io
   ```

3. **Deploy to Environment**
   ```bash
   ./scripts/deploy.sh deploy-staging  # or deploy-production
   ```

4. **Verify Deployment**
   ```bash
   docker-compose logs -f
   curl http://localhost:8000/health
   ```

### Rollback Procedure

```bash
# List available images
docker images movie-sentiment-analysis

# Tag previous version
docker tag movie-sentiment-analysis:<previous-tag> movie-sentiment-analysis:latest

# Redeploy
./scripts/deploy.sh deploy-production
```

## Backup Procedures

### Model Backup

```bash
# Backup models to S3
aws s3 sync ./models s3://<bucket>/models/backup/$(date +%Y%m%d)/

# Backup locally
tar -czvf models_backup_$(date +%Y%m%d).tar.gz ./models/
```

### Configuration Backup

```bash
# Export environment variables
printenv | grep -E "^(LOG_LEVEL|ENVIRONMENT|AWS)" > env_backup.txt

# Backup Terraform state
cp terraform/terraform.tfstate terraform/terraform.tfstate.backup
```

## Scaling Operations

### Horizontal Scaling (ECS)

```bash
# Increase task count
aws ecs update-service \
  --cluster movie-sentiment-cluster \
  --service movie-sentiment-service \
  --desired-count 5
```

### Vertical Scaling

Update Terraform variables:

```hcl
variable "cpu_units" {
  default = 1024  # Increase from 512
}

variable "memory" {
  default = 2048  # Increase from 1024
}
```

Apply changes:
```bash
terraform apply -var="cpu_units=1024" -var="memory=2048"
```

## Log Management

### Log Rotation

Docker automatically rotates logs. Configure in daemon.json:

```json
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
```

### Log Analysis

```bash
# Search for errors
docker-compose logs | grep -i error

# Export logs for analysis
docker-compose logs > logs_$(date +%Y%m%d).txt

# CloudWatch Logs Insights query
fields @timestamp, @message
| filter @message like /ERROR/
| sort @timestamp desc
| limit 20
```

## Security Operations

### Security Scanning

```bash
# Scan image for vulnerabilities
trivy image movie-sentiment-analysis:latest

# Scan with severity threshold
trivy image --severity HIGH,CRITICAL movie-sentiment-analysis:latest
```

### Access Management

```bash
# Rotate AWS credentials
aws iam create-access-key --user-name <username>

# Update GitHub secrets
gh secret set AWS_ACCESS_KEY_ID <new-key>
gh secret set AWS_SECRET_ACCESS_KEY <new-secret>
```

## Performance Tuning

### Container Optimization

```yaml
# docker-compose.yml
services:
  training:
    deploy:
      resources:
        limits:
          cpus: '2'
          memory: 4G
```

### Python Optimization

```python
# Enable garbage collection optimization
import gc
gc.set_threshold(700, 10, 10)

# Use environment variable
export PYTHONHASHSEED=0
```

## Incident Response

### Incident Severity Levels

| Level | Description | Response Time |
|-------|-------------|---------------|
| P1 | Production down | 15 minutes |
| P2 | Major feature broken | 1 hour |
| P3 | Minor issue | 4 hours |
| P4 | Low priority | 24 hours |

### Incident Response Steps

1. **Identify**
   - Check monitoring dashboards
   - Review recent deployments
   - Examine error logs

2. **Contain**
   - Scale up resources if needed
   - Rollback if necessary
   - Enable maintenance mode

3. **Resolve**
   - Apply fix
   - Verify resolution
   - Update documentation

4. **Post-Mortem**
   - Document timeline
   - Identify root cause
   - Implement preventive measures

### Emergency Contacts

| Role | Contact |
|------|---------|
| On-Call Engineer | [Contact Info] |
| DevOps Lead | [Contact Info] |
| Security Team | [Contact Info] |

## Maintenance Windows

### Scheduled Maintenance

- **Frequency**: Weekly
- **Duration**: 2 hours
- **Window**: Sunday 02:00-04:00 UTC

### Maintenance Tasks

```bash
# Update base images
docker pull python:3.11-slim
./scripts/deploy.sh build prod

# Clean up resources
./scripts/deploy.sh cleanup

# Update dependencies
pip install --upgrade -r requirements.txt
```

## Monitoring Dashboards

### Key Metrics to Monitor

| Metric | Threshold | Action |
|--------|-----------|--------|
| CPU > 80% | 5 minutes | Scale out |
| Memory > 80% | 5 minutes | Scale out |
| Response Time > 500ms | 2 minutes | Investigate |
| Error Rate > 1% | 1 minute | Alert |

### CloudWatch Dashboard

```bash
# Create dashboard
aws cloudwatch put-dashboard \
  --dashboard-name movie-sentiment \
  --dashboard-body file://dashboard.json
```

## Cost Management

### Monthly Cost Review

```bash
# AWS cost explorer
aws ce get-cost-and-usage \
  --time-period Start=2024-01-01,End=2024-01-31 \
  --granularity MONTHLY \
  --metrics BlendedCost
```

### Cost Optimization Actions

- Right-size instances
- Use Spot instances for non-production
- Implement auto-scaling
- Clean up unused resources
