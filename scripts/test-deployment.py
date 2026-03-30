#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
部署测试脚本 - Python版本
用于验证部署后的API功能
"""

import sys
import json
import time
import requests
from typing import Dict, Any

# 默认API端点
DEFAULT_API_URL = "http://localhost:8000"

class Colors:
    GREEN = '\033[92m'
    RED = '\033[91m'
    YELLOW = '\033[93m'
    CYAN = '\033[96m'
    END = '\033[0m'

def success(msg: str):
    print(f"{Colors.GREEN}[PASS]{Colors.END} {msg}")

def error(msg: str):
    print(f"{Colors.RED}[FAIL]{Colors.END} {msg}")

def info(msg: str):
    print(f"{Colors.CYAN}[INFO]{Colors.END} {msg}")

def warning(msg: str):
    print(f"{Colors.YELLOW}[WARN]{Colors.END} {msg}")

class DeploymentTester:
    def __init__(self, api_url: str):
        self.api_url = api_url.rstrip('/')
        self.passed = 0
        self.failed = 0
        self.warnings = 0
    
    def test_health_check(self) -> bool:
        """测试健康检查端点"""
        info("测试健康检查端点...")
        try:
            response = requests.get(f"{self.api_url}/health", timeout=10)
            if response.status_code == 200:
                data = response.json()
                if data.get("status") == "healthy":
                    success("健康检查通过")
                    self.passed += 1
                    return True
                else:
                    warning(f"健康检查返回非健康状态: {data}")
                    self.warnings += 1
                    return False
            else:
                error(f"健康检查失败: HTTP {response.status_code}")
                self.failed += 1
                return False
        except Exception as e:
            error(f"健康检查异常: {e}")
            self.failed += 1
            return False
    
    def test_root_endpoint(self) -> bool:
        """测试根端点"""
        info("测试根端点...")
        try:
            response = requests.get(self.api_url, timeout=10)
            if response.status_code == 200:
                success("根端点访问正常")
                self.passed += 1
                return True
            else:
                error(f"根端点访问失败: HTTP {response.status_code}")
                self.failed += 1
                return False
        except Exception as e:
            error(f"根端点测试异常: {e}")
            self.failed += 1
            return False
    
    def test_model_info(self) -> bool:
        """测试模型信息端点"""
        info("测试模型信息端点...")
        try:
            response = requests.get(f"{self.api_url}/model/info", timeout=10)
            if response.status_code == 200:
                data = response.json()
                if "model_name" in data and "version" in data:
                    success(f"模型信息获取成功: {data['model_name']} v{data['version']}")
                    self.passed += 1
                    return True
                else:
                    warning("模型信息缺少必要字段")
                    self.warnings += 1
                    return False
            else:
                error(f"模型信息获取失败: HTTP {response.status_code}")
                self.failed += 1
                return False
        except Exception as e:
            error(f"模型信息测试异常: {e}")
            self.failed += 1
            return False
    
    def test_prediction(self) -> bool:
        """测试预测端点"""
        info("测试预测端点...")
        try:
            test_text = "This movie was absolutely fantastic!"
            response = requests.post(
                f"{self.api_url}/predict",
                json={"text": test_text},
                timeout=10
            )
            if response.status_code == 200:
                data = response.json()
                if "sentiment" in data and "confidence" in data:
                    success(f"预测成功: {data['sentiment']} (置信度: {data['confidence']:.2f})")
                    self.passed += 1
                    return True
                else:
                    warning("预测结果缺少必要字段")
                    self.warnings += 1
                    return False
            else:
                error(f"预测失败: HTTP {response.status_code}")
                self.failed += 1
                return False
        except Exception as e:
            error(f"预测测试异常: {e}")
            self.failed += 1
            return False
    
    def test_batch_prediction(self) -> bool:
        """测试批量预测端点"""
        info("测试批量预测端点...")
        try:
            test_texts = [
                "This movie was great!",
                "This movie was terrible!",
                "It was okay."
            ]
            response = requests.post(
                f"{self.api_url}/predict/batch",
                json={"texts": test_texts},
                timeout=30
            )
            if response.status_code == 200:
                data = response.json()
                if "predictions" in data and len(data["predictions"]) == len(test_texts):
                    success(f"批量预测成功: {len(data['predictions'])} 个结果")
                    self.passed += 1
                    return True
                else:
                    warning("批量预测结果格式不正确")
                    self.warnings += 1
                    return False
            else:
                error(f"批量预测失败: HTTP {response.status_code}")
                self.failed += 1
                return False
        except Exception as e:
            error(f"批量预测测试异常: {e}")
            self.failed += 1
            return False
    
    def test_error_handling(self) -> bool:
        """测试错误处理"""
        info("测试错误处理...")
        try:
            # 测试空文本
            response = requests.post(
                f"{self.api_url}/predict",
                json={"text": ""},
                timeout=10
            )
            if response.status_code == 422:
                success("空文本验证正常工作")
                self.passed += 1
                return True
            else:
                warning(f"空文本验证返回非预期状态码: {response.status_code}")
                self.warnings += 1
                return False
        except Exception as e:
            error(f"错误处理测试异常: {e}")
            self.failed += 1
            return False
    
    def test_performance(self) -> bool:
        """测试性能"""
        info("测试性能...")
        try:
            test_text = "Performance test text"
            times = []
            
            for _ in range(5):
                start = time.time()
                response = requests.post(
                    f"{self.api_url}/predict",
                    json={"text": test_text},
                    timeout=10
                )
                elapsed = time.time() - start
                times.append(elapsed)
            
            avg_time = sum(times) / len(times)
            if avg_time < 1.0:
                success(f"性能良好: 平均响应时间 {avg_time:.3f}s")
                self.passed += 1
                return True
            elif avg_time < 3.0:
                warning(f"性能一般: 平均响应时间 {avg_time:.3f}s")
                self.warnings += 1
                return True
            else:
                error(f"性能较差: 平均响应时间 {avg_time:.3f}s")
                self.failed += 1
                return False
        except Exception as e:
            error(f"性能测试异常: {e}")
            self.failed += 1
            return False
    
    def test_metrics(self) -> bool:
        """测试指标端点"""
        info("测试指标端点...")
        try:
            response = requests.get(f"{self.api_url}/metrics", timeout=10)
            if response.status_code == 200:
                success("指标端点访问正常")
                self.passed += 1
                return True
            else:
                warning(f"指标端点返回非预期状态码: {response.status_code}")
                self.warnings += 1
                return False
        except Exception as e:
            warning(f"指标端点测试异常: {e}")
            self.warnings += 1
            return False
    
    def run_all_tests(self) -> bool:
        """运行所有测试"""
        print(f"{Colors.CYAN}========================================{Colors.END}")
        print(f"{Colors.CYAN}  部署测试工具{Colors.END}")
        print(f"{Colors.CYAN}========================================{Colors.END}")
        print(f"API URL: {self.api_url}")
        print()
        
        tests = [
            self.test_health_check,
            self.test_root_endpoint,
            self.test_model_info,
            self.test_prediction,
            self.test_batch_prediction,
            self.test_error_handling,
            self.test_performance,
            self.test_metrics,
        ]
        
        for test in tests:
            try:
                test()
            except Exception as e:
                error(f"测试执行异常: {e}")
                self.failed += 1
        
        # 输出总结
        print()
        print(f"{Colors.CYAN}========================================{Colors.END}")
        print(f"{Colors.CYAN}  测试结果总结{Colors.END}")
        print(f"{Colors.CYAN}========================================{Colors.END}")
        print()
        
        print(f"{Colors.GREEN}通过: {self.passed}{Colors.END}")
        print(f"{Colors.RED}失败: {self.failed}{Colors.END}")
        print(f"{Colors.YELLOW}警告: {self.warnings}{Colors.END}")
        print()
        
        total = self.passed + self.failed + self.warnings
        if total > 0:
            pass_rate = (self.passed / total) * 100
            color = Colors.GREEN if self.failed == 0 else Colors.RED
            print(f"{color}通过率: {pass_rate:.1f}%{Colors.END}")
        
        print()
        
        if self.failed == 0:
            print(f"{Colors.GREEN}OK - 所有关键测试通过!{Colors.END}")
            return True
        else:
            print(f"{Colors.RED}ERROR - 部分测试失败{Colors.END}")
            return False

def main():
    api_url = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_API_URL
    
    tester = DeploymentTester(api_url)
    success = tester.run_all_tests()
    
    sys.exit(0 if success else 1)

if __name__ == "__main__":
    main()
