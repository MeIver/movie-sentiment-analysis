# PowerShell 本地开发环境脚本
param(
    [string]$Command = "start"
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Resolve-Path (Join-Path $ScriptDir "..")

Write-Host "=== 本地开发环境启动 ==="

Set-Location $ProjectRoot

switch ($Command) {
    "start" {
        Write-Host "启动开发环境 (API + Jupyter)..."
        docker-compose up -d dev api
        Write-Host ""
        Write-Host "服务已启动:"
        Write-Host "API: http://localhost:8000"
        Write-Host "API Docs: http://localhost:8000/docs"
        Write-Host "Jupyter: http://localhost:8888?token=dev123"
    }
    
    "stop" {
        Write-Host "停止开发环境..."
        docker-compose down
    }
    
    "train" {
        Write-Host "启动模型训练..."
        docker-compose run --rm dev python src/train.py --download
    }
    
    "shell" {
        Write-Host "进入开发容器 shell..."
        docker-compose run --rm dev bash
    }
    
    "logs" {
        Write-Host "查看日志..."
        docker-compose logs -f
    }
    
    "clean" {
        Write-Host "清理开发环境..."
        docker-compose down -v --rmi local
    }
    
    default {
        Write-Host "用法: .\local-dev.ps1 {start|stop|train|shell|logs|clean}"
        exit 1
    }
}
