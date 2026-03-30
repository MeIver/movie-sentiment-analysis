param(
    [Parameter(Position=0)]
    [ValidateSet("build", "push", "deploy-local", "deploy-staging", "deploy-production", "train", "stop", "logs", "cleanup", "help")]
    [string]$Command = "help",
    
    [Parameter(Position=1)]
    [string]$Argument = ""
)

$ErrorActionPreference = "Stop"

$SCRIPT_DIR = Split-Path -Parent $MyInvocation.MyCommand.Path
$PROJECT_ROOT = Split-Path -Parent $SCRIPT_DIR

$IMAGE_NAME = if ($env:IMAGE_NAME) { $env:IMAGE_NAME } else { "movie-sentiment-analysis" }
$IMAGE_TAG = if ($env:IMAGE_TAG) { $env:IMAGE_TAG } else { "latest" }
$DOCKER_REGISTRY = if ($env:DOCKER_REGISTRY) { $env:DOCKER_REGISTRY } else { "ghcr.io" }

function Write-LogInfo {
    param([string]$Message)
    Write-Host "[INFO] $Message" -ForegroundColor Blue
}

function Write-LogSuccess {
    param([string]$Message)
    Write-Host "[SUCCESS] $Message" -ForegroundColor Green
}

function Write-LogWarning {
    param([string]$Message)
    Write-Host "[WARNING] $Message" -ForegroundColor Yellow
}

function Write-LogError {
    param([string]$Message)
    Write-Host "[ERROR] $Message" -ForegroundColor Red
}

function Test-Prerequisites {
    Write-LogInfo "Checking prerequisites..."
    
    $missingTools = @()
    
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        $missingTools += "docker"
    }
    
    if (-not (Get-Command docker-compose -ErrorAction SilentlyContinue)) {
        $missingTools += "docker-compose"
    }
    
    if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
        $missingTools += "python"
    }
    
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        $missingTools += "git"
    }
    
    if ($missingTools.Count -gt 0) {
        Write-LogError "Missing required tools: $($missingTools -join ', ')"
        exit 1
    }
    
    Write-LogSuccess "All prerequisites satisfied"
}

function Build-Image {
    param([string]$Environment = "dev")
    
    Write-LogInfo "Building Docker image for $Environment environment..."
    
    Push-Location $PROJECT_ROOT
    
    if ($Environment -eq "prod") {
        $buildDate = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        docker build `
            --build-arg BUILD_DATE="$buildDate" `
            --build-arg VERSION="$IMAGE_TAG" `
            -t "${IMAGE_NAME}:${IMAGE_TAG}" `
            -f Dockerfile .
    }
    else {
        docker build `
            -t "${IMAGE_NAME}:${IMAGE_TAG}" `
            -f Dockerfile.dev .
    }
    
    Pop-Location
    
    Write-LogSuccess "Image built successfully: ${IMAGE_NAME}:${IMAGE_TAG}"
}

function Push-Image {
    param([string]$Registry = "ghcr.io")
    
    Write-LogInfo "Pushing image to $Registry..."
    
    docker tag "${IMAGE_NAME}:${IMAGE_TAG}" "${Registry}/${IMAGE_NAME}:${IMAGE_TAG}"
    docker push "${Registry}/${IMAGE_NAME}:${IMAGE_TAG}"
    
    Write-LogSuccess "Image pushed successfully"
}

function Deploy-Local {
    Write-LogInfo "Deploying to local environment..."
    
    Push-Location $PROJECT_ROOT
    
    docker-compose up -d --build
    
    Pop-Location
    
    Write-LogSuccess "Local deployment complete"
    Write-LogInfo "Jupyter Notebook: http://localhost:8888"
    Write-LogInfo "MLflow UI: http://localhost:5000"
}

function Deploy-Staging {
    Write-LogInfo "Deploying to staging environment..."
    
    Build-Image "prod"
    Push-Image $DOCKER_REGISTRY
    
    Push-Location $PROJECT_ROOT
    
    $env:DOCKER_REGISTRY = $DOCKER_REGISTRY
    $env:IMAGE_NAME = $IMAGE_NAME
    $env:IMAGE_TAG = $IMAGE_TAG
    
    docker-compose -f docker-compose.prod.yml -p sentiment-staging up -d
    
    Pop-Location
    
    Write-LogSuccess "Staging deployment complete"
}

function Deploy-Production {
    Write-LogInfo "Deploying to production environment..."
    
    Build-Image "prod"
    Push-Image $DOCKER_REGISTRY
    
    Write-LogWarning "Production deployment requires manual approval"
    $confirmation = Read-Host "Continue with production deployment? (y/N)"
    
    if ($confirmation -ne "y" -and $confirmation -ne "Y") {
        Write-LogWarning "Production deployment cancelled"
        exit 0
    }
    
    Push-Location $PROJECT_ROOT
    
    $env:DOCKER_REGISTRY = $DOCKER_REGISTRY
    $env:IMAGE_NAME = $IMAGE_NAME
    $env:IMAGE_TAG = $IMAGE_TAG
    $env:LOG_LEVEL = "WARNING"
    
    docker-compose -f docker-compose.prod.yml -p sentiment-production up -d
    
    Pop-Location
    
    Write-LogSuccess "Production deployment complete"
}

function Invoke-Training {
    Write-LogInfo "Running model training..."
    
    Push-Location $PROJECT_ROOT
    
    if (-not (Test-Path "data")) {
        Write-LogError "Data directory not found. Please ensure data is available."
        exit 1
    }
    
    docker-compose run --rm training
    
    Pop-Location
    
    Write-LogSuccess "Training complete"
}

function Stop-Services {
    Write-LogInfo "Stopping all services..."
    
    Push-Location $PROJECT_ROOT
    
    docker-compose down
    docker-compose -f docker-compose.prod.yml down 2>$null
    
    Pop-Location
    
    Write-LogSuccess "All services stopped"
}

function Show-Logs {
    param([string]$Service = "")
    
    Push-Location $PROJECT_ROOT
    
    if ($Service) {
        docker-compose logs -f $Service
    }
    else {
        docker-compose logs -f
    }
    
    Pop-Location
}

function Invoke-Cleanup {
    Write-LogInfo "Cleaning up Docker resources..."
    
    docker system prune -f
    docker volume prune -f
    
    Write-LogSuccess "Cleanup complete"
}

function Show-Help {
    $helpText = @"
Usage: .\deploy.ps1 -Command <command> [-Argument <argument>]

Commands:
    build              Build Docker image (Argument: dev|prod, default: dev)
    push               Push image to registry (Argument: registry URL)
    deploy-local       Deploy to local environment
    deploy-staging     Deploy to staging environment
    deploy-production  Deploy to production environment
    train              Run model training
    stop               Stop all running services
    logs               Show logs (Argument: optional service name)
    cleanup            Clean up Docker resources
    help               Show this help message

Environment Variables:
    IMAGE_NAME         Docker image name (default: movie-sentiment-analysis)
    IMAGE_TAG          Docker image tag (default: latest)
    DOCKER_REGISTRY    Docker registry URL (default: ghcr.io)

Examples:
    .\deploy.ps1 -Command build -Argument prod
    .\deploy.ps1 -Command deploy-local
    .\deploy.ps1 -Command deploy-staging
    .\deploy.ps1 -Command train
    .\deploy.ps1 -Command logs -Argument training
"@
    Write-Host $helpText
}

switch ($Command) {
    "build" {
        Test-Prerequisites
        Build-Image $Argument
    }
    "push" {
        Push-Image $Argument
    }
    "deploy-local" {
        Test-Prerequisites
        Deploy-Local
    }
    "deploy-staging" {
        Test-Prerequisites
        Deploy-Staging
    }
    "deploy-production" {
        Test-Prerequisites
        Deploy-Production
    }
    "train" {
        Test-Prerequisites
        Invoke-Training
    }
    "stop" {
        Stop-Services
    }
    "logs" {
        Show-Logs $Argument
    }
    "cleanup" {
        Invoke-Cleanup
    }
    "help" {
        Show-Help
    }
}
