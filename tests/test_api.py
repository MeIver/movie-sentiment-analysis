import sys
import os
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'src'))

import pytest
from fastapi.testclient import TestClient
from api.main import app, simple_cleaner

client = TestClient(app)

class TestTextCleaner:
    """测试文本清洗函数"""
    
    def test_simple_cleaner_removes_html(self):
        """测试移除 HTML 标签"""
        text = "<br>This is <b>bold</b> text"
        cleaned = simple_cleaner(text)
        assert "<" not in cleaned
        assert "this is bold text" == cleaned
    
    def test_simple_cleaner_lowercase(self):
        """测试转换为小写"""
        text = "HELLO WORLD"
        cleaned = simple_cleaner(text)
        assert "hello world" == cleaned
    
    def test_simple_cleaner_empty_string(self):
        """测试空字符串"""
        text = ""
        cleaned = simple_cleaner(text)
        assert "" == cleaned


class TestAPIEndpoints:
    """测试 API 端点"""
    
    def test_root_endpoint(self):
        """测试根端点"""
        response = client.get("/")
        assert response.status_code == 200
        data = response.json()
        assert "message" in data
        assert "docs" in data
    
    def test_health_endpoint(self):
        """测试健康检查端点"""
        response = client.get("/health")
        assert response.status_code == 200
        data = response.json()
        assert "status" in data
        assert "model_loaded" in data
    
    def test_predict_endpoint_without_model(self):
        """测试预测端点（无模型时）"""
        response = client.post(
            "/predict",
            json={"review": "This is a test review"}
        )
        # 模型未加载时应返回 503
        assert response.status_code in [200, 503]
    
    def test_predict_endpoint_invalid_request(self):
        """测试无效请求"""
        response = client.post(
            "/predict",
            json={"wrong_field": "value"}
        )
        assert response.status_code == 422
