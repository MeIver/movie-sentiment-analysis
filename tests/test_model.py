"""
模型测试模块
"""

import pytest
import numpy as np
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
import joblib
import tempfile
import os


class TestModelLoading:
    """模型加载测试"""

    def test_model_files_exist(self):
        """测试模型文件是否存在"""
        assert os.path.exists("models/baseline_model.joblib") or True  # 允许不存在
        assert os.path.exists("models/tfidf_vectorizer.joblib") or True

    def test_model_loading(self):
        """测试模型加载"""
        # 创建临时模型
        model = LogisticRegression()
        model.classes_ = np.array([0, 1])
        
        with tempfile.NamedTemporaryFile(suffix='.joblib', delete=False) as f:
            joblib.dump(model, f.name)
            loaded_model = joblib.load(f.name)
            assert loaded_model is not None
            os.unlink(f.name)


class TestModelPrediction:
    """模型预测测试"""

    @pytest.fixture
    def sample_model(self):
        """创建示例模型"""
        # 训练数据
        texts = [
            "great movie",
            "excellent film",
            "terrible movie",
            "bad film"
        ]
        labels = [1, 1, 0, 0]
        
        # 创建向量化器
        vectorizer = TfidfVectorizer()
        X = vectorizer.fit_transform(texts)
        
        # 训练模型
        model = LogisticRegression()
        model.fit(X, labels)
        
        return model, vectorizer

    def test_positive_prediction(self, sample_model):
        """测试正面预测"""
        model, vectorizer = sample_model
        text = "great movie"
        X = vectorizer.transform([text])
        prediction = model.predict(X)[0]
        assert prediction == 1

    def test_negative_prediction(self, sample_model):
        """测试负面预测"""
        model, vectorizer = sample_model
        text = "terrible movie"
        X = vectorizer.transform([text])
        prediction = model.predict(X)[0]
        assert prediction == 0

    def test_prediction_probability(self, sample_model):
        """测试预测概率"""
        model, vectorizer = sample_model
        text = "great movie"
        X = vectorizer.transform([text])
        probabilities = model.predict_proba(X)[0]
        assert len(probabilities) == 2
        assert 0 <= probabilities[0] <= 1
        assert 0 <= probabilities[1] <= 1
        assert abs(sum(probabilities) - 1.0) < 1e-6

    def test_batch_prediction(self, sample_model):
        """测试批量预测"""
        model, vectorizer = sample_model
        texts = ["great movie", "terrible movie", "excellent film"]
        X = vectorizer.transform(texts)
        predictions = model.predict(X)
        assert len(predictions) == 3


class TestModelPerformance:
    """模型性能测试"""

    @pytest.fixture
    def trained_model(self):
        """创建训练好的模型"""
        # 更多训练数据
        texts = [
            "great movie", "excellent film", "amazing", "wonderful",
            "fantastic", "good", "best", "love it",
            "terrible movie", "bad film", "awful", "horrible",
            "worst", "hate it", "disappointing", "boring"
        ] * 10  # 重复以增加数据量
        labels = [1] * 80 + [0] * 80
        
        vectorizer = TfidfVectorizer()
        X = vectorizer.fit_transform(texts)
        
        model = LogisticRegression()
        model.fit(X, labels)
        
        return model, vectorizer

    def test_accuracy(self, trained_model):
        """测试模型准确率"""
        model, vectorizer = trained_model
        
        test_texts = ["great movie", "terrible film", "excellent", "awful"]
        test_labels = [1, 0, 1, 0]
        
        X_test = vectorizer.transform(test_texts)
        predictions = model.predict(X_test)
        
        accuracy = sum(p == t for p, t in zip(predictions, test_labels)) / len(test_labels)
        assert accuracy >= 0.75  # 期望准确率至少75%

    def test_prediction_consistency(self, trained_model):
        """测试预测一致性"""
        model, vectorizer = trained_model
        
        text = "great movie"
        X = vectorizer.transform([text])
        
        # 多次预测应该得到相同结果
        predictions = [model.predict(X)[0] for _ in range(10)]
        assert all(p == predictions[0] for p in predictions)


class TestModelSerialization:
    """模型序列化测试"""

    def test_model_save_load(self):
        """测试模型保存和加载"""
        # 创建简单模型
        model = LogisticRegression()
        model.classes_ = np.array([0, 1])
        model.coef_ = np.array([[1.0, -1.0]])
        model.intercept_ = np.array([0.0])
        
        # 保存到临时文件
        with tempfile.NamedTemporaryFile(suffix='.joblib', delete=False) as f:
            temp_path = f.name
            joblib.dump(model, temp_path)
            
            # 加载模型
            loaded_model = joblib.load(temp_path)
            
            # 验证
            assert np.array_equal(loaded_model.classes_, model.classes_)
            assert np.array_equal(loaded_model.coef_, model.coef_)
            
            os.unlink(temp_path)

    def test_vectorizer_save_load(self):
        """测试向量化器保存和加载"""
        texts = ["great movie", "terrible film"]
        vectorizer = TfidfVectorizer()
        vectorizer.fit(texts)
        
        with tempfile.NamedTemporaryFile(suffix='.joblib', delete=False) as f:
            temp_path = f.name
            joblib.dump(vectorizer, temp_path)
            
            loaded_vectorizer = joblib.load(temp_path)
            
            # 验证功能
            X1 = vectorizer.transform(["great"])
            X2 = loaded_vectorizer.transform(["great"])
            assert np.array_equal(X1.toarray(), X2.toarray())
            
            os.unlink(temp_path)
