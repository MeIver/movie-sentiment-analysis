# 部署测试脚本 - PowerShell版本
# 用于测试部署是否成功

param(
    [string]$Endpoint = "http://localhost:8000",
    [int]$Timeout = 30,
    [switch]$Verbose
)

$ErrorActionPreference = "Stop"

# 颜色定义
function Write-Info { param($Message) Write-Host "[INFO] $Message" -ForegroundColor Blue }
function Write-Success { param($Message) Write-Host "[PASS] $Message" -ForegroundColor Green }
function Write-Error { param($Message) Write-Host "[FAIL] $Message" -ForegroundColor Red }
function Write-Warning { param($Message) Write-Host "[WARN] $Message" -ForegroundColor Yellow }

# 测试结果
$script:TestResults = @()
$script:PassCount = 0
$script:FailCount = 0

function Add-TestResult {
    param($Name, $Passed, $Message)
    $script:TestResults += [PSCustomObject]@{
        Name = $Name
        Passed = $Passed
        Message = $Message
    }
    if ($Passed) {
        $script:PassCount++
    } else {
        $script:FailCount++
    }
}

# 测试1: 健康检查端点
function Test-HealthEndpoint {
    Write-Info "测试健康检查端点..."
    try {
        $response = Invoke-RestMethod -Uri "$Endpoint/health" -Method GET -TimeoutSec $Timeout
        if ($response.status -eq "healthy") {
            Write-Success "健康检查通过"
            Add-TestResult -Name "Health Endpoint" -Passed $true -Message "Status: $($response.status)"
        } else {
            Write-Error "健康检查失败: 状态为 $($response.status)"
            Add-TestResult -Name "Health Endpoint" -Passed $false -Message "Status: $($response.status)"
        }
    }
    catch {
        Write-Error "健康检查请求失败: $_"
        Add-TestResult -Name "Health Endpoint" -Passed $false -Message $_.Exception.Message
    }
}

# 测试2: 根路径
function Test-RootEndpoint {
    Write-Info "测试根路径..."
    try {
        $response = Invoke-RestMethod -Uri $Endpoint -Method GET -TimeoutSec $Timeout
        if ($response.service) {
            Write-Success "根路径响应正常"
            Add-TestResult -Name "Root Endpoint" -Passed $true -Message "Service: $($response.service)"
        } else {
            Write-Error "根路径响应异常"
            Add-TestResult -Name "Root Endpoint" -Passed $false -Message "Missing service field"
        }
    }
    catch {
        Write-Error "根路径请求失败: $_"
        Add-TestResult -Name "Root Endpoint" -Passed $false -Message $_.Exception.Message
    }
}

# 测试3: 模型信息端点
function Test-ModelInfoEndpoint {
    Write-Info "测试模型信息端点..."
    try {
        $response = Invoke-RestMethod -Uri "$Endpoint/model/info" -Method GET -TimeoutSec $Timeout
        if ($response.loaded -eq $true) {
            Write-Success "模型已加载"
            Add-TestResult -Name "Model Info" -Passed $true -Message "Version: $($response.version)"
        } else {
            Write-Error "模型未加载"
            Add-TestResult -Name "Model Info" -Passed $false -Message "Model not loaded"
        }
    }
    catch {
        Write-Error "模型信息请求失败: $_"
        Add-TestResult -Name "Model Info" -Passed $false -Message $_.Exception.Message
    }
}

# 测试4: 预测端点 - 正面情感
function Test-PredictPositive {
    Write-Info "测试预测端点 (正面情感)..."
    try {
        $body = @{
            text = "This movie is absolutely fantastic! I loved every minute of it."
        } | ConvertTo-Json
        
        $response = Invoke-RestMethod -Uri "$Endpoint/predict" -Method POST -Body $body -ContentType "application/json" -TimeoutSec $Timeout
        
        if ($response.sentiment -eq "positive" -and $response.confidence -gt 0) {
            Write-Success "正面情感预测成功"
            Add-TestResult -Name "Predict Positive" -Passed $true -Message "Confidence: $($response.confidence)"
        } else {
            Write-Error "正面情感预测失败"
            Add-TestResult -Name "Predict Positive" -Passed $false -Message "Unexpected response"
        }
    }
    catch {
        Write-Error "正面情感预测请求失败: $_"
        Add-TestResult -Name "Predict Positive" -Passed $false -Message $_.Exception.Message
    }
}

# 测试5: 预测端点 - 负面情感
function Test-PredictNegative {
    Write-Info "测试预测端点 (负面情感)..."
    try {
        $body = @{
            text = "This movie was terrible. Complete waste of time and money."
        } | ConvertTo-Json
        
        $response = Invoke-RestMethod -Uri "$Endpoint/predict" -Method POST -Body $body -ContentType "application/json" -TimeoutSec $Timeout
        
        if ($response.sentiment -eq "negative" -and $response.confidence -gt 0) {
            Write-Success "负面情感预测成功"
            Add-TestResult -Name "Predict Negative" -Passed $true -Message "Confidence: $($response.confidence)"
        } else {
            Write-Error "负面情感预测失败"
            Add-TestResult -Name "Predict Negative" -Passed $false -Message "Unexpected response"
        }
    }
    catch {
        Write-Error "负面情感预测请求失败: $_"
        Add-TestResult -Name "Predict Negative" -Passed $false -Message $_.Exception.Message
    }
}

# 测试6: 批量预测端点
function Test-PredictBatch {
    Write-Info "测试批量预测端点..."
    try {
        $texts = @(
            "Great movie!",
            "Terrible film.",
            "It was okay."
        )
        
        $response = Invoke-RestMethod -Uri "$Endpoint/predict/batch" -Method POST -Body ($texts | ConvertTo-Json) -ContentType "application/json" -TimeoutSec $Timeout
        
        if ($response.count -eq 3 -and $response.results.Count -eq 3) {
            Write-Success "批量预测成功"
            Add-TestResult -Name "Predict Batch" -Passed $true -Message "Count: $($response.count)"
        } else {
            Write-Error "批量预测失败"
            Add-TestResult -Name "Predict Batch" -Passed $false -Message "Count mismatch"
        }
    }
    catch {
        Write-Error "批量预测请求失败: $_"
        Add-TestResult -Name "Predict Batch" -Passed $false -Message $_.Exception.Message
    }
}

# 测试7: 错误处理
function Test-ErrorHandling {
    Write-Info "测试错误处理..."
    try {
        # 测试空文本
        $body = @{ text = "" } | ConvertTo-Json
        try {
            Invoke-RestMethod -Uri "$Endpoint/predict" -Method POST -Body $body -ContentType "application/json" -TimeoutSec $Timeout
            Write-Warning "空文本应该返回错误"
            Add-TestResult -Name "Error Handling" -Passed $false -Message "Should reject empty text"
        }
        catch {
            if ($_.Exception.Response.StatusCode -eq 422) {
                Write-Success "错误处理正确 (422)"
                Add-TestResult -Name "Error Handling" -Passed $true -Message "Correctly rejected empty text"
            } else {
                Write-Error "错误处理异常"
                Add-TestResult -Name "Error Handling" -Passed $false -Message "Unexpected status code"
            }
        }
    }
    catch {
        Write-Error "错误处理测试失败: $_"
        Add-TestResult -Name "Error Handling" -Passed $false -Message $_.Exception.Message
    }
}

# 测试8: 性能测试
function Test-Performance {
    Write-Info "测试性能..."
    try {
        $times = @()
        $body = @{ text = "This is a test review for performance measurement." } | ConvertTo-Json
        
        for ($i = 0; $i -lt 5; $i++) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $null = Invoke-RestMethod -Uri "$Endpoint/predict" -Method POST -Body $body -ContentType "application/json" -TimeoutSec $Timeout
            $sw.Stop()
            $times += $sw.ElapsedMilliseconds
        }
        
        $avgTime = ($times | Measure-Object -Average).Average
        $maxTime = ($times | Measure-Object -Maximum).Maximum
        
        if ($avgTime -lt 1000) {
            Write-Success "性能测试通过 (平均: $([math]::Round($avgTime, 2))ms)"
            Add-TestResult -Name "Performance" -Passed $true -Message "Avg: $([math]::Round($avgTime, 2))ms, Max: ${maxTime}ms"
        } else {
            Write-Warning "性能较慢 (平均: $([math]::Round($avgTime, 2))ms)"
            Add-TestResult -Name "Performance" -Passed $true -Message "Slow: $([math]::Round($avgTime, 2))ms"
        }
    }
    catch {
        Write-Error "性能测试失败: $_"
        Add-TestResult -Name "Performance" -Passed $false -Message $_.Exception.Message
    }
}

# 测试9: 指标端点
function Test-MetricsEndpoint {
    Write-Info "测试指标端点..."
    try {
        $response = Invoke-WebRequest -Uri "$Endpoint/metrics" -Method GET -TimeoutSec $Timeout
        if ($response.StatusCode -eq 200 -and $response.Content -match "prometheus") {
            Write-Success "指标端点正常"
            Add-TestResult -Name "Metrics Endpoint" -Passed $true -Message "Prometheus metrics available"
        } else {
            Write-Error "指标端点异常"
            Add-TestResult -Name "Metrics Endpoint" -Passed $false -Message "Unexpected response"
        }
    }
    catch {
        Write-Error "指标端点请求失败: $_"
        Add-TestResult -Name "Metrics Endpoint" -Passed $false -Message $_.Exception.Message
    }
}

# 主函数
function Main {
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  部署测试工具" -ForegroundColor Cyan
    Write-Host "  Endpoint: $Endpoint" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
    
    # 执行所有测试
    Test-HealthEndpoint
    Test-RootEndpoint
    Test-ModelInfoEndpoint
    Test-PredictPositive
    Test-PredictNegative
    Test-PredictBatch
    Test-ErrorHandling
    Test-Performance
    Test-MetricsEndpoint
    
    # 输出总结
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "  测试结果总结" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""
    
    foreach ($result in $script:TestResults) {
        $color = if ($result.Passed) { "Green" } else { "Red" }
        $status = if ($result.Passed) { "PASS" } else { "FAIL" }
        Write-Host "[$status] $($result.Name): $($result.Message)" -ForegroundColor $color
    }
    
    Write-Host ""
    Write-Host "总计: $($script:TestResults.Count) | 通过: $script:PassCount | 失败: $script:FailCount" -ForegroundColor $(if ($script:FailCount -eq 0) { "Green" } else { "Red" })
    Write-Host ""
    
    if ($script:FailCount -eq 0) {
        Write-Host "✓ 所有测试通过!" -ForegroundColor Green
        exit 0
    } else {
        Write-Host "✗ 部分测试失败" -ForegroundColor Red
        exit 1
    }
}

# 执行主函数
Main
