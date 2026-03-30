# 配置验证脚本 - PowerShell版本
# 用于验证所有配置文件的正确性

param(
    [string]$ConfigPath = ".",
    [switch]$Verbose,
    [switch]$Fix
)

$ErrorActionPreference = "Stop"
$exitCode = 0

# 颜色定义
function Write-Info { param($Message) Write-Host "[INFO] $Message" -ForegroundColor Blue }
function Write-Success { param($Message) Write-Host "[PASS] $Message" -ForegroundColor Green }
function Write-Error { param($Message) Write-Host "[FAIL] $Message" -ForegroundColor Red }
function Write-Warning { param($Message) Write-Host "[WARN] $Message" -ForegroundColor Yellow }

# 测试结果收集
$script:testResults = @()
$script:passCount = 0
$script:failCount = 0
$script:warnCount = 0

function Add-TestResult {
    param($Name, $Status, $Message)
    $script:testResults += [PSCustomObject]@{
        Name = $Name
        Status = $Status
        Message = $Message
    }
    if ($Status -eq "PASS") {
        $script:passCount++
    } elseif ($Status -eq "FAIL") {
        $script:failCount++
    } else {
        $script:warnCount++
    }
}

# 1. 验证Docker配置
function Test-DockerConfig {
    Write-Info "验证 Docker 配置..."
    
    # 检查Dockerfile
    if (Test-Path "Dockerfile") {
        try {
            $dockerfileContent = Get-Content "Dockerfile" -Raw
            
            # 检查多阶段构建
            if ($dockerfileContent -match "FROM.*as") {
                Write-Success "Dockerfile 使用多阶段构建"
                Add-TestResult -Name "Dockerfile Multi-stage" -Status "PASS" -Message "使用多阶段构建"
            } else {
                Write-Warning "Dockerfile 建议使用多阶段构建"
                Add-TestResult -Name "Dockerfile Multi-stage" -Status "WARN" -Message "建议使用多阶段构建"
            }
            
            # 检查非root用户
            if ($dockerfileContent -match "USER") {
                Write-Success "Dockerfile 设置了非root用户"
                Add-TestResult -Name "Dockerfile Non-root User" -Status "PASS" -Message "设置了非root用户"
            } else {
                Write-Warning "Dockerfile 建议设置非root用户"
                Add-TestResult -Name "Dockerfile Non-root User" -Status "WARN" -Message "建议设置非root用户"
            }
            
            # 检查健康检查
            if ($dockerfileContent -match "HEALTHCHECK") {
                Write-Success "Dockerfile 包含健康检查"
                Add-TestResult -Name "Dockerfile Healthcheck" -Status "PASS" -Message "包含健康检查"
            } else {
                Write-Warning "Dockerfile 建议添加健康检查"
                Add-TestResult -Name "Dockerfile Healthcheck" -Status "WARN" -Message "建议添加健康检查"
            }
            
            Add-TestResult -Name "Dockerfile Existence" -Status "PASS" -Message "Dockerfile 存在"
        }
        catch {
            Write-Error "Dockerfile 验证失败: $_"
            Add-TestResult -Name "Dockerfile" -Status "FAIL" -Message $_.Exception.Message
            $script:exitCode = 1
        }
    } else {
        Write-Error "Dockerfile 不存在"
        Add-TestResult -Name "Dockerfile Existence" -Status "FAIL" -Message "文件不存在"
        $script:exitCode = 1
    }
    
    # 检查docker-compose.yml
    if (Test-Path "docker-compose.yml") {
        try {
            $composeContent = Get-Content "docker-compose.yml" -Raw
            if ($composeContent -match "version:") {
                Write-Success "docker-compose.yml 格式正确"
                Add-TestResult -Name "docker-compose.yml" -Status "PASS" -Message "格式正确"
            }
        }
        catch {
            Write-Error "docker-compose.yml 验证失败: $_"
            Add-TestResult -Name "docker-compose.yml" -Status "FAIL" -Message $_.Exception.Message
            $script:exitCode = 1
        }
    } else {
        Write-Warning "docker-compose.yml 不存在"
        Add-TestResult -Name "docker-compose.yml" -Status "WARN" -Message "文件不存在"
    }
}

# 2. 验证Terraform配置
function Test-TerraformConfig {
    Write-Info "验证 Terraform 配置..."
    
    $tfPath = "infrastructure/terraform"
    if (Test-Path $tfPath) {
        Add-TestResult -Name "Terraform Directory" -Status "PASS" -Message "目录存在"
        
        # 检查必要文件
        $requiredFiles = @("main.tf", "variables.tf")
        foreach ($file in $requiredFiles) {
            $filePath = Join-Path $tfPath $file
            if (Test-Path $filePath) {
                Write-Success "找到必要文件: $file"
                Add-TestResult -Name "Terraform File: $file" -Status "PASS" -Message "文件存在"
            } else {
                Write-Warning "缺少文件: $file"
                Add-TestResult -Name "Terraform File: $file" -Status "WARN" -Message "文件不存在"
            }
        }
    } else {
        Write-Warning "Terraform 配置目录不存在"
        Add-TestResult -Name "Terraform Directory" -Status "WARN" -Message "目录不存在"
    }
}

# 3. 验证GitHub Actions配置
function Test-GitHubActionsConfig {
    Write-Info "验证 GitHub Actions 配置..."
    
    $workflowsPath = ".github/workflows"
    if (Test-Path $workflowsPath) {
        $workflowFiles = Get-ChildItem -Path $workflowsPath -Filter "*.yml"
        
        if ($workflowFiles.Count -eq 0) {
            Write-Warning "没有找到工作流文件"
            Add-TestResult -Name "GitHub Actions Workflows" -Status "WARN" -Message "没有工作流文件"
            return
        }
        
        foreach ($file in $workflowFiles) {
            try {
                $content = Get-Content $file.FullName -Raw
                
                # 检查必要的字段
                $hasName = $content -match "^name:"
                $hasOn = $content -match "^on:"
                $hasJobs = $content -match "^jobs:"
                
                if ($hasName -and $hasOn -and $hasJobs) {
                    Write-Success "$($file.Name) 格式正确"
                    Add-TestResult -Name "Workflow: $($file.Name)" -Status "PASS" -Message "格式正确"
                } else {
                    Write-Error "$($file.Name) 缺少必要字段"
                    Add-TestResult -Name "Workflow: $($file.Name)" -Status "FAIL" -Message "缺少必要字段"
                    $script:exitCode = 1
                }
            }
            catch {
                Write-Error "$($file.Name) 验证失败: $_"
                Add-TestResult -Name "Workflow: $($file.Name)" -Status "FAIL" -Message $_.Exception.Message
                $script:exitCode = 1
            }
        }
    } else {
        Write-Warning "GitHub Actions 工作流目录不存在"
        Add-TestResult -Name "GitHub Actions Directory" -Status "WARN" -Message "目录不存在"
    }
}

# 4. 验证监控配置
function Test-MonitoringConfig {
    Write-Info "验证监控配置..."
    
    $monitoringPath = "monitoring"
    if (Test-Path $monitoringPath) {
        Add-TestResult -Name "Monitoring Directory" -Status "PASS" -Message "目录存在"
        
        # 检查Prometheus配置
        $prometheusConfig = Join-Path $monitoringPath "prometheus.yml"
        if (Test-Path $prometheusConfig) {
            try {
                $content = Get-Content $prometheusConfig -Raw
                if ($content -match "scrape_configs:") {
                    Write-Success "Prometheus 配置格式正确"
                    Add-TestResult -Name "Prometheus Config" -Status "PASS" -Message "格式正确"
                } else {
                    Write-Warning "Prometheus 配置可能缺少 scrape_configs"
                    Add-TestResult -Name "Prometheus Config" -Status "WARN" -Message "可能缺少 scrape_configs"
                }
            }
            catch {
                Write-Error "Prometheus 配置验证失败: $_"
                Add-TestResult -Name "Prometheus Config" -Status "FAIL" -Message $_.Exception.Message
            }
        } else {
            Write-Warning "Prometheus 配置文件不存在"
            Add-TestResult -Name "Prometheus Config" -Status "WARN" -Message "文件不存在"
        }
        
        # 检查告警规则
        $alertRules = Join-Path $monitoringPath "alert_rules.yml"
        if (Test-Path $alertRules) {
            Write-Success "找到告警规则文件"
            Add-TestResult -Name "Alert Rules" -Status "PASS" -Message "文件存在"
        } else {
            Write-Warning "告警规则文件不存在"
            Add-TestResult -Name "Alert Rules" -Status "WARN" -Message "文件不存在"
        }
    } else {
        Write-Warning "监控配置目录不存在"
        Add-TestResult -Name "Monitoring Directory" -Status "WARN" -Message "目录不存在"
    }
}

# 5. 验证Python依赖
function Test-PythonDependencies {
    Write-Info "验证 Python 依赖..."
    
    $reqFiles = @("requirements.txt", "requirements-dev.txt")
    
    foreach ($file in $reqFiles) {
        if (Test-Path $file) {
            try {
                $lines = Get-Content $file
                $packageLines = $lines | Where-Object { $_ -match "^\w+" }
                
                Write-Success "$file 包含 $($packageLines.Count) 个包"
                Add-TestResult -Name "Dependencies: $file" -Status "PASS" -Message "$($packageLines.Count) 个包"
            }
            catch {
                Write-Error "$file 验证失败: $_"
                Add-TestResult -Name "Dependencies: $file" -Status "FAIL" -Message $_.Exception.Message
            }
        } else {
            Write-Warning "$file 不存在"
            Add-TestResult -Name "Dependencies: $file" -Status "WARN" -Message "文件不存在"
        }
    }
}

# 6. 验证脚本权限
function Test-ScriptPermissions {
    Write-Info "验证脚本..."
    
    $scriptsPath = "scripts"
    if (Test-Path $scriptsPath) {
        $scripts = Get-ChildItem -Path $scriptsPath -Filter "*.sh"
        
        if ($scripts.Count -eq 0) {
            Write-Warning "没有找到shell脚本"
            Add-TestResult -Name "Shell Scripts" -Status "WARN" -Message "没有脚本"
            return
        }
        
        foreach ($script in $scripts) {
            $content = Get-Content $script.FullName -TotalCount 1
            if ($content -match "^#!/bin/bash" -or $content -match "^#!/bin/sh") {
                Write-Success "$($script.Name) 有正确的shebang"
                Add-TestResult -Name "Script: $($script.Name)" -Status "PASS" -Message "shebang正确"
            } else {
                Write-Warning "$($script.Name) 缺少shebang"
                Add-TestResult -Name "Script: $($script.Name)" -Status "WARN" -Message "缺少shebang"
            }
        }
    } else {
        Write-Warning "脚本目录不存在"
        Add-TestResult -Name "Scripts Directory" -Status "WARN" -Message "目录不存在"
    }
}

# 7. 验证文档
function Test-Documentation {
    Write-Info "验证文档..."
    
    $docsPath = "docs"
    $requiredDocs = @(
        "architecture.md",
        "deployment.md",
        "operations.md",
        "troubleshooting.md"
    )
    
    $foundDocs = 0
    foreach ($doc in $requiredDocs) {
        $docPath = Join-Path $docsPath $doc
        if (Test-Path $docPath) {
            Write-Success "找到文档: $doc"
            $foundDocs++
            Add-TestResult -Name "Doc: $doc" -Status "PASS" -Message "文件存在"
        } else {
            Write-Warning "缺少文档: $doc"
            Add-TestResult -Name "Doc: $doc" -Status "WARN" -Message "文件不存在"
        }
    }
    
    Write-Info "文档覆盖率: $foundDocs/$($requiredDocs.Count)"
}

# 8. 验证Makefile
function Test-Makefile {
    Write-Info "验证 Makefile..."
    
    if (Test-Path "Makefile") {
        $content = Get-Content "Makefile" -Raw
        
        # 检查必要的target
        $requiredTargets = @("help", "test", "build", "deploy")
        $foundTargets = 0
        
        foreach ($target in $requiredTargets) {
            if ($content -match "^$target`:" -or $content -match "\n$target`:") {
                $foundTargets++
            }
        }
        
        if ($foundTargets -eq $requiredTargets.Count) {
            Write-Success "Makefile 包含所有必要target"
            Add-TestResult -Name "Makefile Targets" -Status "PASS" -Message "包含所有必要target"
        } else {
            Write-Warning "Makefile 缺少部分target ($foundTargets/$($requiredTargets.Count))"
            Add-TestResult -Name "Makefile Targets" -Status "WARN" -Message "缺少部分target"
        }
        
        Add-TestResult -Name "Makefile Existence" -Status "PASS" -Message "文件存在"
    } else {
        Write-Warning "Makefile 不存在"
        Add-TestResult -Name "Makefile Existence" -Status "WARN" -Message "文件不存在"
    }
}

# 主函数
function Main {
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  配置验证工具" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
    
    # 执行所有验证
    Test-DockerConfig
    Test-TerraformConfig
    Test-GitHubActionsConfig
    Test-MonitoringConfig
    Test-PythonDependencies
    Test-ScriptPermissions
    Test-Documentation
    Test-Makefile
    
    # 输出总结
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  验证结果总结" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
    
    Write-Host "通过: $script:passCount" -ForegroundColor Green
    Write-Host "失败: $script:failCount" -ForegroundColor Red
    Write-Host "警告: $script:warnCount" -ForegroundColor Yellow
    Write-Host ""
    
    $total = $script:passCount + $script:failCount + $script:warnCount
    if ($total -gt 0) {
        $passRate = [math]::Round(($script:passCount / $total) * 100, 2)
        Write-Host "通过率: $passRate%" -ForegroundColor $(if ($script:failCount -eq 0) { "Green" } else { "Red" })
    }
    
    Write-Host ""
    
    # 详细结果
    if ($Verbose) {
        Write-Host "详细结果:" -ForegroundColor Cyan
        foreach ($result in $script:testResults) {
            $color = switch ($result.Status) {
                "PASS" { "Green" }
                "FAIL" { "Red" }
                default { "Yellow" }
            }
            Write-Host "  [$($result.Status)] $($result.Name): $($result.Message)" -ForegroundColor $color
        }
        Write-Host ""
    }
    
    # 失败详情
    $failures = $script:testResults | Where-Object { $_.Status -eq "FAIL" }
    if ($failures) {
        Write-Host "失败的测试:" -ForegroundColor Red
        foreach ($failure in $failures) {
            Write-Host "  - $($failure.Name): $($failure.Message)" -ForegroundColor Red
        }
        Write-Host ""
    }
    
    if ($script:exitCode -eq 0) {
        Write-Host "OK - 所有关键验证通过!" -ForegroundColor Green
    } else {
        Write-Host "ERROR - 部分验证失败，请检查上述错误" -ForegroundColor Red
    }
    
    exit $script:exitCode
}

# 执行主函数
Main
