"""
API测试模块
"""

import pytest
from fastapi.testclient import TestClient
from inference.api import app, load_model

client = TestClient(app)


@pytest.fixture(scope="module", autouse=True)
def setup_model():
    """测试前加载模型"""
    load_model()


class TestHealthEndpoints:
    """健康检查端点测试"""

    def test_root(self):
        """测试根路径"""
        response = client.get("/")
        assert response.status_code == 200
        assert "service" in response.json()

    def test_health(self):
        """测试健康检查"""
        response = client.get("/health")
        assert response.status_code == 200
        data = response.json()
        assert data["status"] == "healthy"
        assert "timestamp" in data
        assert "uptime_seconds" in data

    def test_model_info(self):
        """测试模型信息"""
        response = client.get("/model/info")
        assert response.status_code == 200
        data = response.json()
        assert "loaded" in data


class TestPredictionEndpoints:
    """预测端点测试"""

    def test_predict_positive(self):
        """测试正面情感预测"""
        response = client.post(
            "/predict",
            json={"text": "This movie is absolutely fantastic! I loved it."}
        )
        assert response.status_code == 200
        data = response.json()
        assert data["sentiment"] == "positive"
        assert 0 <= data["confidence"] <= 1
        assert "probabilities" in data
        assert "processing_time_ms" in data

    def test_predict_negative(self):
        """测试负面情感预测"""
        response = client.post(
            "/predict",
            json={"text": "This movie was terrible. Complete waste of time."}
        )
        assert response.status_code == 200
        data = response.json()
        assert data["sentiment"] == "negative"
        assert 0 <= data["confidence"] <= 1

    def test_predict_empty_text(self):
        """测试空文本"""
        response = client.post(
            "/predict",
            json={"text": ""}
        )
        assert response.status_code == 422  # Validation error

    def test_predict_long_text(self):
        """测试长文本"""
        long_text = "Great movie! " * 1000
        response = client.post(
            "/predict",
            json={"text": long_text}
        )
        assert response.status_code == 200

    def test_predict_invalid_json(self):
        """测试无效JSON"""
        response = client.post(
            "/predict",
            data="invalid json",
            headers={"Content-Type": "application/json"}
        )
        assert response.status_code == 422

    def test_predict_batch(self):
        """测试批量预测"""
        texts = [
            "Great movie!",
            "Terrible film.",
            "It was okay."
        ]
        response = client.post(
            "/predict/batch",
            json=texts
        )
        assert response.status_code == 200
        data = response.json()
        assert len(data["results"]) == 3
        assert data["count"] == 3


class TestMetricsEndpoint:
    """指标端点测试"""

    def test_metrics(self):
        """测试Prometheus指标"""
        response = client.get("/metrics")
        assert response.status_code == 200
        assert "prometheus" in response.headers["content-type"]


class TestErrorHandling:
    """错误处理测试"""

    def test_404(self):
        """测试404错误"""
        response = client.get("/nonexistent")
        assert response.status_code == 404

    def test_method_not_allowed(self):
        """测试方法不允许"""
        response = client.post("/health")
        assert response.status_code == 405


class TestPerformance:
    """性能测试"""

    def test_response_time(self):
        """测试响应时间"""
        import time
        start = time.time()
        response = client.post(
            "/predict",
            json={"text": "This is a test review."}
        )
        elapsed = (time.time() - start) * 1000
        assert response.status_code == 200
        assert elapsed < 1000  # 响应时间应小于1秒

    @pytest.mark.parametrize("text", [
        "Good movie!",
        "Bad movie!",
        "Average movie.",
        "Excellent!",
        "Disappointing."
    ])
    def test_multiple_predictions(self, text):
        """测试多个预测"""
        response = client.post(
            "/predict",
            json={"text": text}
        )
        assert response.status_code == 200
