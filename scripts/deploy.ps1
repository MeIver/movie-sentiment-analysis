# PowerShell 部署脚本
param(
    [string]$Environment = "development",
    [string]$Region = "us-east-1"
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Resolve-Path (Join-Path $ScriptDir "..")
$ProjectName = "movie-sentiment"

Write-Host "=== 部署脚本启动 ==="
Write-Host "环境: $Environment"
Write-Host "区域: $Region"

function Test-Dependencies {
    Write-Host "检查依赖..."
    
    if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
        Write-Error "错误: AWS CLI 未安装"
        exit 1
    }
    
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Write-Error "错误: Docker 未安装"
        exit 1
    }
    
    if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) {
        Write-Error "错误: Terraform 未安装"
        exit 1
    }
    
    Write-Host "依赖检查完成"
}

function Test-AWSConfig {
    Write-Host "配置 AWS..."
    
    try {
        aws sts get-caller-identity | Out-Null
    }
    catch {
        Write-Error "错误: AWS 认证失败，请运行 aws configure"
        exit 1
    }
    
    Write-Host "AWS 配置完成"
}

function Build-PushImage {
    Write-Host "构建并推送 Docker 镜像..."
    
    Set-Location $ProjectRoot
    
    $AccountId = aws sts get-caller-identity --query Account --output text
    $ECRRepository = "${AccountId}.dkr.ecr.${Region}.amazonaws.com/${ProjectName}-api-${Environment}"
    
    aws ecr get-login-password --region $Region | docker login --username AWS --password-stdin "${AccountId}.dkr.ecr.${Region}.amazonaws.com"
    
    docker build -t "${ProjectName}-api" .
    $GitHash = git rev-parse --short HEAD
    docker tag "${ProjectName}-api:latest" "${ECRRepository}:latest"
    docker tag "${ProjectName}-api:latest" "${ECRRepository}:${GitHash}"
    docker push "${ECRRepository}:latest"
    docker push "${ECRRepository}:${GitHash}"
    
    Write-Host "Docker 镜像推送完成"
}

function Deploy-Infrastructure {
    Write-Host "部署基础设施 (Terraform)..."
    
    Set-Location (Join-Path $ProjectRoot "terraform")
    
    terraform init -input=false
    try {
        terraform workspace select $Environment -no-color
    }
    catch {
        terraform workspace new $Environment
    }
    terraform apply -var "environment=$Environment" -var "aws_region=$Region" -auto-approve
    
    Write-Host "基础设施部署完成"
}

function Deploy-Service {
    Write-Host "部署 ECS 服务..."
    
    Set-Location $ProjectRoot
    
    $ClusterName = "${ProjectName}-cluster-${Environment}"
    $ServiceName = "${ProjectName}-api-service-${Environment}"
    
    aws ecs update-service `
        --cluster $ClusterName `
        --service $ServiceName `
        --force-new-deployment `
        --region $Region
    
    Write-Host "ECS 服务部署完成"
}

# 主流程
Test-Dependencies
Test-AWSConfig
Build-PushImage
Deploy-Infrastructure
Deploy-Service

Write-Host ""
Write-Host "=== 部署完成 ==="
$ApiEndpoint = terraform -chdir=(Join-Path $ProjectRoot "terraform") output -raw api_endpoint
Write-Host "API 端点: $ApiEndpoint"
Write-Host "查看日志: aws logs tail --follow --region $Region /ecs/${ProjectName}-api-${Environment}"
