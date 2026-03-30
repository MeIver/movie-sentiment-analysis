# Troubleshooting Guide

## Table of Contents

1. [Container Issues](#container-issues)
2. [Network Issues](#network-issues)
3. [Training Issues](#training-issues)
4. [Deployment Issues](#deployment-issues)
5. [Performance Issues](#performance-issues)
6. [Security Issues](#security-issues)

## Container Issues

### Container Won't Start

**Symptoms:**
- Container exits immediately after starting
- Error: "Cannot start service"

**Diagnosis:**
```bash
# Check container logs
docker logs <container-id>

# Check container status
docker ps -a

# Inspect container configuration
docker inspect <container-id>
```

**Solutions:**

1. **Missing dependencies**
   ```bash
   # Rebuild image
   docker-compose build --no-cache
   ```

2. **Permission issues**
   ```bash
   # Check file permissions
   ls -la data/ models/
   
   # Fix permissions
   chmod -R 755 data/ models/
   ```

3. **Memory limits**
   ```bash
   # Increase memory limit
   docker-compose.yml:
   deploy:
     resources:
       limits:
         memory: 4G
   ```

### Container Health Check Failing

**Symptoms:**
- Container marked as unhealthy
- Automatic restarts

**Diagnosis:**
```bash
# Check health check status
docker inspect --format='{{json .State.Health}}' <container-id> | jq

# Run health check manually
docker exec <container-id> curl -f http://localhost:8000/health
```

**Solutions:**

1. **Health check endpoint not responding**
   ```bash
   # Check if service is running
   docker exec <container-id> ps aux
   
   # Check port binding
   docker exec <container-id> netstat -tlnp
   ```

2. **Health check timeout too short**
   ```yaml
   # Increase timeout in docker-compose.yml
   healthcheck:
     timeout: 10s
     start_period: 60s
   ```

### Container Out of Memory (OOM)

**Symptoms:**
- Container killed unexpectedly
- Exit code 137

**Diagnosis:**
```bash
# Check memory usage
docker stats <container-id>

# Check system logs
dmesg | grep -i "killed process"
```

**Solutions:**

1. **Increase memory limit**
   ```yaml
   deploy:
     resources:
       limits:
         memory: 8G
   ```

2. **Optimize application memory usage**
   ```python
   # Use generators instead of lists
   def process_data():
       for chunk in pd.read_csv('data.csv', chunksize=10000):
           yield chunk
   ```

## Network Issues

### Service Unreachable

**Symptoms:**
- Connection refused
- Timeout errors

**Diagnosis:**
```bash
# Check port binding
docker port <container-id>

# Check network connectivity
docker network inspect bridge

# Test connectivity
docker exec <container-id> curl http://localhost:8000
```

**Solutions:**

1. **Port not exposed**
   ```yaml
   # Add port mapping in docker-compose.yml
   ports:
     - "8000:8000"
   ```

2. **Wrong network**
   ```bash
   # Connect to correct network
   docker network connect sentiment-network <container-id>
   ```

### DNS Resolution Issues

**Symptoms:**
- Cannot resolve hostnames
- API calls fail

**Diagnosis:**
```bash
# Check DNS resolution
docker exec <container-id> nslookup google.com

# Check DNS configuration
docker exec <container-id> cat /etc/resolv.conf
```

**Solutions:**

1. **Use custom DNS**
   ```yaml
   # docker-compose.yml
   services:
     training:
       dns:
         - 8.8.8.8
         - 8.8.4.4
   ```

## Training Issues

### Data Loading Errors

**Symptoms:**
- FileNotFoundError
- Empty dataframe

**Diagnosis:**
```bash
# Check data directory
ls -la data/

# Check file encoding
file data/IMDB\ Dataset.csv

# Check file permissions
stat data/IMDB\ Dataset.csv
```

**Solutions:**

1. **Mount data volume**
   ```yaml
   volumes:
     - ./data:/app/data:ro
   ```

2. **Check file path in code**
   ```python
   import os
   print(os.path.exists('data/IMDB Dataset.csv'))
   ```

### Model Training Slow

**Symptoms:**
- Training takes too long
- CPU/GPU not fully utilized

**Diagnosis:**
```bash
# Check CPU usage
docker stats

# Check if using GPU
docker exec <container-id> nvidia-smi
```

**Solutions:**

1. **Increase CPU allocation**
   ```yaml
   deploy:
     resources:
       limits:
         cpus: '4'
   ```

2. **Enable GPU support**
   ```yaml
   # docker-compose.yml
   deploy:
     resources:
       reservations:
         devices:
           - driver: nvidia
             count: 1
             capabilities: [gpu]
   ```

### Memory Error During Training

**Symptoms:**
- MemoryError exception
- Process killed

**Diagnosis:**
```bash
# Monitor memory during training
watch -n 1 'docker stats --no-stream'
```

**Solutions:**

1. **Process data in chunks**
   ```python
   # Use chunked processing
   for chunk in pd.read_csv('data.csv', chunksize=10000):
       process(chunk)
   ```

2. **Reduce feature dimensions**
   ```python
   # Reduce TF-IDF features
   vectorizer = TfidfVectorizer(max_features=1000)
   ```

## Deployment Issues

### Docker Build Fails

**Symptoms:**
- Build error
- Cannot install dependencies

**Diagnosis:**
```bash
# Build with verbose output
docker build --progress=plain .

# Check build cache
docker builder prune
```

**Solutions:**

1. **Clear build cache**
   ```bash
   docker builder prune -a
   docker-compose build --no-cache
   ```

2. **Fix dependency issues**
   ```bash
   # Update requirements.txt
   pip install --upgrade pip
   pip freeze > requirements.txt
   ```

### Terraform Apply Fails

**Symptoms:**
- Resource creation fails
- State lock issues

**Diagnosis:**
```bash
# Check Terraform plan
terraform plan

# Check state
terraform state list
```

**Solutions:**

1. **State lock issue**
   ```bash
   # Force unlock
   terraform force-unlock <LOCK_ID>
   ```

2. **Resource already exists**
   ```bash
   # Import existing resource
   terraform import aws_s3_bucket.models <bucket-name>
   ```

### CI/CD Pipeline Fails

**Symptoms:**
- GitHub Actions workflow fails
- Tests fail

**Diagnosis:**
```bash
# Check workflow logs
gh run view <run-id>

# Run tests locally
pytest -v
```

**Solutions:**

1. **Fix test failures**
   ```bash
   # Run with verbose output
   pytest -v --tb=long
   ```

2. **Fix linting errors**
   ```bash
   # Auto-fix formatting
   black .
   isort .
   ruff check --fix .
   ```

## Performance Issues

### Slow Response Times

**Symptoms:**
- High latency
- Request timeouts

**Diagnosis:**
```bash
# Check response time
curl -w "@curl-format.txt" -o /dev/null -s http://localhost:8000/predict

# Monitor resources
docker stats
```

**Solutions:**

1. **Enable caching**
   ```python
   from functools import lru_cache
   
   @lru_cache(maxsize=1000)
   def predict(text):
       # Prediction logic
   ```

2. **Scale horizontally**
   ```bash
   terraform apply -var="desired_count=5"
   ```

### High CPU Usage

**Symptoms:**
- CPU at 100%
- System unresponsive

**Diagnosis:**
```bash
# Find CPU-heavy processes
docker exec <container-id> top

# Profile Python code
python -m cProfile -o profile.stats src/train_baseline.py
```

**Solutions:**

1. **Optimize code**
   ```python
   # Use vectorized operations
   df['cleaned'] = df['text'].str.lower()
   # Instead of
   df['cleaned'] = df['text'].apply(lambda x: x.lower())
   ```

2. **Limit CPU usage**
   ```yaml
   deploy:
     resources:
       limits:
         cpus: '2'
   ```

## Security Issues

### Vulnerability Found

**Symptoms:**
- Trivy scan shows vulnerabilities
- Security alert

**Diagnosis:**
```bash
# Run security scan
trivy image movie-sentiment-analysis:latest

# Check specific CVE
trivy image --vuln-id CVE-2024-XXXX movie-sentiment-analysis:latest
```

**Solutions:**

1. **Update base image**
   ```dockerfile
   FROM python:3.11-slim-bookworm  # Use latest stable
   ```

2. **Update dependencies**
   ```bash
   pip install --upgrade -r requirements.txt
   pip-audit
   ```

### Unauthorized Access

**Symptoms:**
- Suspicious activity
- Failed login attempts

**Diagnosis:**
```bash
# Check access logs
docker-compose logs | grep -i "unauthorized"

# Check IAM access
aws iam get-access-key-last-used --access-key-id <key-id>
```

**Solutions:**

1. **Rotate credentials**
   ```bash
   # Generate new AWS keys
   aws iam create-access-key --user-name <username>
   
   # Update secrets
   gh secret set AWS_ACCESS_KEY_ID
   gh secret set AWS_SECRET_ACCESS_KEY
   ```

2. **Review IAM policies**
   ```bash
   # Check attached policies
   aws iam list-attached-user-policies --user-name <username>
   ```

## Getting Help

### Collect Diagnostic Information

```bash
# System information
docker version
docker-compose version
python --version

# Container information
docker inspect <container-id> > container_info.json
docker logs <container-id> > container_logs.txt

# Resource usage
docker stats --no-stream > resource_usage.txt
```

### Useful Commands Reference

```bash
# Restart all services
docker-compose restart

# Rebuild and restart
docker-compose up -d --build

# View logs
docker-compose logs -f --tail=100

# Execute command in container
docker-compose exec training bash

# Clean up everything
docker-compose down -v --rmi all
```

### Support Channels

1. Check documentation in `docs/` directory
2. Search existing GitHub issues
3. Open a new issue with diagnostic information
