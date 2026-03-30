#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
配置验证脚本 - Python版本
用于验证所有配置文件的正确性
"""

import os
import sys
import re
import yaml
from pathlib import Path
from typing import List, Dict, Tuple

# 颜色定义
class Colors:
    BLUE = '\033[94m'
    GREEN = '\033[92m'
    RED = '\033[91m'
    YELLOW = '\033[93m'
    CYAN = '\033[96m'
    END = '\033[0m'

def info(msg: str):
    print(f"{Colors.BLUE}[INFO]{Colors.END} {msg}")

def success(msg: str):
    print(f"{Colors.GREEN}[PASS]{Colors.END} {msg}")

def error(msg: str):
    print(f"{Colors.RED}[FAIL]{Colors.END} {msg}")

def warning(msg: str):
    print(f"{Colors.YELLOW}[WARN]{Colors.END} {msg}")

# 测试结果收集
class TestResults:
    def __init__(self):
        self.results: List[Dict] = []
        self.pass_count = 0
        self.fail_count = 0
        self.warn_count = 0
    
    def add(self, name: str, status: str, message: str):
        self.results.append({
            'name': name,
            'status': status,
            'message': message
        })
        if status == "PASS":
            self.pass_count += 1
        elif status == "FAIL":
            self.fail_count += 1
        else:
            self.warn_count += 1

results = TestResults()
exit_code = 0

# 1. 验证Docker配置
def test_docker_config():
    info("验证 Docker 配置...")
    
    # 检查Dockerfile
    if os.path.exists("Dockerfile"):
        try:
            with open("Dockerfile", "r", encoding='utf-8') as f:
                content = f.read()
            
            # 检查多阶段构建
            if re.search(r'FROM.*as', content, re.IGNORECASE):
                success("Dockerfile 使用多阶段构建")
                results.add("Dockerfile Multi-stage", "PASS", "使用多阶段构建")
            else:
                warning("Dockerfile 建议使用多阶段构建")
                results.add("Dockerfile Multi-stage", "WARN", "建议使用多阶段构建")
            
            # 检查非root用户
            if re.search(r'USER', content, re.IGNORECASE):
                success("Dockerfile 设置了非root用户")
                results.add("Dockerfile Non-root User", "PASS", "设置了非root用户")
            else:
                warning("Dockerfile 建议设置非root用户")
                results.add("Dockerfile Non-root User", "WARN", "建议设置非root用户")
            
            # 检查健康检查
            if re.search(r'HEALTHCHECK', content, re.IGNORECASE):
                success("Dockerfile 包含健康检查")
                results.add("Dockerfile Healthcheck", "PASS", "包含健康检查")
            else:
                warning("Dockerfile 建议添加健康检查")
                results.add("Dockerfile Healthcheck", "WARN", "建议添加健康检查")
            
            results.add("Dockerfile Existence", "PASS", "Dockerfile 存在")
        except Exception as e:
            error(f"Dockerfile 验证失败: {e}")
            results.add("Dockerfile", "FAIL", str(e))
            global exit_code
            exit_code = 1
    else:
        error("Dockerfile 不存在")
        results.add("Dockerfile Existence", "FAIL", "文件不存在")
        exit_code = 1
    
    # 检查docker-compose.yml
    if os.path.exists("docker-compose.yml"):
        try:
            with open("docker-compose.yml", "r", encoding='utf-8') as f:
                content = f.read()
            if 'version:' in content:
                success("docker-compose.yml 格式正确")
                results.add("docker-compose.yml", "PASS", "格式正确")
        except Exception as e:
            error(f"docker-compose.yml 验证失败: {e}")
            results.add("docker-compose.yml", "FAIL", str(e))
            exit_code = 1
    else:
        warning("docker-compose.yml 不存在")
        results.add("docker-compose.yml", "WARN", "文件不存在")

# 2. 验证Terraform配置
def test_terraform_config():
    info("验证 Terraform 配置...")
    
    tf_path = "infrastructure/terraform"
    if os.path.exists(tf_path):
        results.add("Terraform Directory", "PASS", "目录存在")
        
        # 检查必要文件
        required_files = ["main.tf", "variables.tf"]
        for file in required_files:
            file_path = os.path.join(tf_path, file)
            if os.path.exists(file_path):
                success(f"找到必要文件: {file}")
                results.add(f"Terraform File: {file}", "PASS", "文件存在")
            else:
                warning(f"缺少文件: {file}")
                results.add(f"Terraform File: {file}", "WARN", "文件不存在")
    else:
        warning("Terraform 配置目录不存在")
        results.add("Terraform Directory", "WARN", "目录不存在")

# 3. 验证GitHub Actions配置
def test_github_actions_config():
    info("验证 GitHub Actions 配置...")
    
    workflows_path = ".github/workflows"
    if os.path.exists(workflows_path):
        workflow_files = list(Path(workflows_path).glob("*.yml"))
        
        if not workflow_files:
            warning("没有找到工作流文件")
            results.add("GitHub Actions Workflows", "WARN", "没有工作流文件")
            return
        
        for file in workflow_files:
            try:
                with open(file, "r", encoding='utf-8') as f:
                    content = f.read()
                
                # 检查必要的字段
                has_name = re.search(r'^name:', content, re.MULTILINE)
                has_on = re.search(r'^on:', content, re.MULTILINE)
                has_jobs = re.search(r'^jobs:', content, re.MULTILINE)
                
                if has_name and has_on and has_jobs:
                    success(f"{file.name} 格式正确")
                    results.add(f"Workflow: {file.name}", "PASS", "格式正确")
                else:
                    error(f"{file.name} 缺少必要字段")
                    results.add(f"Workflow: {file.name}", "FAIL", "缺少必要字段")
                    global exit_code
                    exit_code = 1
            except Exception as e:
                error(f"{file.name} 验证失败: {e}")
                results.add(f"Workflow: {file.name}", "FAIL", str(e))
                exit_code = 1
    else:
        warning("GitHub Actions 工作流目录不存在")
        results.add("GitHub Actions Directory", "WARN", "目录不存在")

# 4. 验证监控配置
def test_monitoring_config():
    info("验证监控配置...")
    
    monitoring_path = "monitoring"
    if os.path.exists(monitoring_path):
        results.add("Monitoring Directory", "PASS", "目录存在")
        
        # 检查Prometheus配置
        prometheus_config = os.path.join(monitoring_path, "prometheus.yml")
        if os.path.exists(prometheus_config):
            try:
                with open(prometheus_config, "r", encoding='utf-8') as f:
                    content = f.read()
                if 'scrape_configs:' in content:
                    success("Prometheus 配置格式正确")
                    results.add("Prometheus Config", "PASS", "格式正确")
                else:
                    warning("Prometheus 配置可能缺少 scrape_configs")
                    results.add("Prometheus Config", "WARN", "可能缺少 scrape_configs")
            except Exception as e:
                error(f"Prometheus 配置验证失败: {e}")
                results.add("Prometheus Config", "FAIL", str(e))
        else:
            warning("Prometheus 配置文件不存在")
            results.add("Prometheus Config", "WARN", "文件不存在")
        
        # 检查告警规则
        alert_rules = os.path.join(monitoring_path, "alert_rules.yml")
        if os.path.exists(alert_rules):
            success("找到告警规则文件")
            results.add("Alert Rules", "PASS", "文件存在")
        else:
            warning("告警规则文件不存在")
            results.add("Alert Rules", "WARN", "文件不存在")
    else:
        warning("监控配置目录不存在")
        results.add("Monitoring Directory", "WARN", "目录不存在")

# 5. 验证Python依赖
def test_python_dependencies():
    info("验证 Python 依赖...")
    
    req_files = ["requirements.txt", "requirements-dev.txt"]
    
    for file in req_files:
        if os.path.exists(file):
            try:
                with open(file, "r", encoding='utf-8') as f:
                    lines = f.readlines()
                package_lines = [l for l in lines if re.match(r'^\w+', l.strip())]
                
                success(f"{file} 包含 {len(package_lines)} 个包")
                results.add(f"Dependencies: {file}", "PASS", f"{len(package_lines)} 个包")
            except Exception as e:
                error(f"{file} 验证失败: {e}")
                results.add(f"Dependencies: {file}", "FAIL", str(e))
        else:
            warning(f"{file} 不存在")
            results.add(f"Dependencies: {file}", "WARN", "文件不存在")

# 6. 验证脚本权限
def test_script_permissions():
    info("验证脚本...")
    
    scripts_path = "scripts"
    if os.path.exists(scripts_path):
        scripts = list(Path(scripts_path).glob("*.sh"))
        
        if not scripts:
            warning("没有找到shell脚本")
            results.add("Shell Scripts", "WARN", "没有脚本")
            return
        
        for script in scripts:
            with open(script, "r", encoding='utf-8') as f:
                first_line = f.readline().strip()
            if first_line.startswith("#!/bin/bash") or first_line.startswith("#!/bin/sh"):
                success(f"{script.name} 有正确的shebang")
                results.add(f"Script: {script.name}", "PASS", "shebang正确")
            else:
                warning(f"{script.name} 缺少shebang")
                results.add(f"Script: {script.name}", "WARN", "缺少shebang")
    else:
        warning("脚本目录不存在")
        results.add("Scripts Directory", "WARN", "目录不存在")

# 7. 验证文档
def test_documentation():
    info("验证文档...")
    
    docs_path = "docs"
    required_docs = [
        "architecture.md",
        "deployment.md",
        "operations.md",
        "troubleshooting.md"
    ]
    
    found_docs = 0
    for doc in required_docs:
        doc_path = os.path.join(docs_path, doc)
        if os.path.exists(doc_path):
            success(f"找到文档: {doc}")
            found_docs += 1
            results.add(f"Doc: {doc}", "PASS", "文件存在")
        else:
            warning(f"缺少文档: {doc}")
            results.add(f"Doc: {doc}", "WARN", "文件不存在")
    
    info(f"文档覆盖率: {found_docs}/{len(required_docs)}")

# 8. 验证Makefile
def test_makefile():
    info("验证 Makefile...")
    
    if os.path.exists("Makefile"):
        with open("Makefile", "r", encoding='utf-8') as f:
            content = f.read()
        
        # 检查必要的target
        required_targets = ["help", "test", "build", "deploy"]
        found_targets = 0
        
        for target in required_targets:
            if re.search(rf'^{target}:', content, re.MULTILINE):
                found_targets += 1
        
        if found_targets == len(required_targets):
            success("Makefile 包含所有必要target")
            results.add("Makefile Targets", "PASS", "包含所有必要target")
        else:
            warning(f"Makefile 缺少部分target ({found_targets}/{len(required_targets)})")
            results.add("Makefile Targets", "WARN", "缺少部分target")
        
        results.add("Makefile Existence", "PASS", "文件存在")
    else:
        warning("Makefile 不存在")
        results.add("Makefile Existence", "WARN", "文件不存在")

# 主函数
def main():
    print(f"{Colors.CYAN}========================================{Colors.END}")
    print(f"{Colors.CYAN}  配置验证工具{Colors.END}")
    print(f"{Colors.CYAN}========================================{Colors.END}")
    print()
    
    # 执行所有验证
    test_docker_config()
    test_terraform_config()
    test_github_actions_config()
    test_monitoring_config()
    test_python_dependencies()
    test_script_permissions()
    test_documentation()
    test_makefile()
    
    # 输出总结
    print()
    print(f"{Colors.CYAN}========================================{Colors.END}")
    print(f"{Colors.CYAN}  验证结果总结{Colors.END}")
    print(f"{Colors.CYAN}========================================{Colors.END}")
    print()
    
    print(f"{Colors.GREEN}通过: {results.pass_count}{Colors.END}")
    print(f"{Colors.RED}失败: {results.fail_count}{Colors.END}")
    print(f"{Colors.YELLOW}警告: {results.warn_count}{Colors.END}")
    print()
    
    total = results.pass_count + results.fail_count + results.warn_count
    if total > 0:
        pass_rate = round((results.pass_count / total) * 100, 2)
        color = Colors.GREEN if results.fail_count == 0 else Colors.RED
        print(f"{color}通过率: {pass_rate}%{Colors.END}")
    
    print()
    
    # 失败详情
    failures = [r for r in results.results if r['status'] == "FAIL"]
    if failures:
        print(f"{Colors.RED}失败的测试:{Colors.END}")
        for failure in failures:
            print(f"  - {failure['name']}: {failure['message']}")
        print()
    
    global exit_code
    if exit_code == 0:
        print(f"{Colors.GREEN}OK - 所有关键验证通过!{Colors.END}")
    else:
        print(f"{Colors.RED}ERROR - 部分验证失败，请检查上述错误{Colors.END}")
    
    return exit_code

if __name__ == "__main__":
    sys.exit(main())
