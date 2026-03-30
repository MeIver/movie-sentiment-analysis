"""
情感分析推理API
提供RESTful接口进行情感预测
"""

import os
import logging
from datetime import datetime
from typing import Dict, Any, Optional

import joblib
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST
from starlette.responses import Response

# 配置日志
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

# Prometheus指标
PREDICTION_COUNTER = Counter(
    'sentiment_predictions_total',
    'Total number of predictions',
    ['sentiment']
)
PREDICTION_LATENCY = Histogram(
    'sentiction_prediction_latency_seconds',
    'Prediction latency in seconds'
)
REQUEST_COUNTER = Counter(
    'http_requests_total',
    'Total HTTP requests',
    ['method', 'endpoint', 'status']
)

# 创建FastAPI应用
app = FastAPI(
    title="电影情感分析API",
    description="基于机器学习的电影评论情感分析服务",
    version="1.0.0",
    docs_url="/docs",
    redoc_url="/redoc"
)

# CORS配置
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# 请求/响应模型
class PredictionRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=10000, description="待分析的文本")
    model_version: Optional[str] = Field(None, description="指定模型版本")

class PredictionResponse(BaseModel):
    sentiment: str = Field(..., description="情感标签 (positive/negative)")
    confidence: float = Field(..., ge=0, le=1, description="置信度")
    probabilities: Dict[str, float] = Field(..., description="各类别概率")
    processing_time_ms: float = Field(..., description="处理时间(毫秒)")
    model_version: str = Field(..., description="使用的模型版本")

class HealthResponse(BaseModel):
    status: str = Field(..., description="服务状态")
    timestamp: str = Field(..., description="当前时间戳")
    model_loaded: bool = Field(..., description="模型是否已加载")
    model_version: Optional[str] = Field(None, description="模型版本")
    uptime_seconds: float = Field(..., description="运行时间(秒)")

class ModelInfoResponse(BaseModel):
    loaded: bool = Field(..., description="模型是否已加载")
    version: Optional[str] = Field(None, description="模型版本")
    model_type: Optional[str] = Field(None, description="模型类型")
    features: Optional[int] = Field(None, description="特征数量")

# 全局变量
model = None
vectorizer = None
model_version = "unknown"
start_time = datetime.now()

def load_model():
    """加载模型和向量化器"""
    global model, vectorizer, model_version
    
    model_path = os.environ.get("MODEL_PATH", "/app/models")
    
    try:
        model_file = os.path.join(model_path, "baseline_model.joblib")
        vectorizer_file = os.path.join(model_path, "tfidf_vectorizer.joblib")
        
        logger.info(f"加载模型: {model_file}")
        model = joblib.load(model_file)
        
        logger.info(f"加载向量化器: {vectorizer_file}")
        vectorizer = joblib.load(vectorizer_file)
        
        # 尝试从环境变量或文件获取版本
        version_file = os.path.join(model_path, "version.txt")
        if os.path.exists(version_file):
            with open(version_file, 'r') as f:
                model_version = f.read().strip()
        else:
            model_version = os.environ.get("MODEL_VERSION", "baseline")
        
        logger.info(f"模型加载成功，版本: {model_version}")
        return True
        
    except Exception as e:
        logger.error(f"模型加载失败: {e}")
        return False

@app.on_event("startup")
async def startup_event():
    """应用启动时加载模型"""
    logger.info("应用启动中...")
    load_model()

@app.middleware("http")
async def metrics_middleware(request: Request, call_next):
    """记录请求指标"""
    import time
    start = time.time()
    
    response = await call_next(request)
    
    duration = time.time() - start
    REQUEST_COUNTER.labels(
        method=request.method,
        endpoint=request.url.path,
        status=response.status_code
    ).inc()
    
    return response

@app.get("/", response_model=Dict[str, str])
async def root():
    """根路径"""
    return {
        "service": "电影情感分析API",
        "version": "1.0.0",
        "docs": "/docs",
        "health": "/health"
    }

@app.get("/health", response_model=HealthResponse)
async def health():
    """健康检查端点"""
    uptime = (datetime.now() - start_time).total_seconds()
    
    return HealthResponse(
        status="healthy" if model is not None else "unhealthy",
        timestamp=datetime.utcnow().isoformat(),
        model_loaded=model is not None,
        model_version=model_version if model else None,
        uptime_seconds=uptime
    )

@app.get("/model/info", response_model=ModelInfoResponse)
async def model_info():
    """获取模型信息"""
    if model is None:
        return ModelInfoResponse(loaded=False)
    
    return ModelInfoResponse(
        loaded=True,
        version=model_version,
        model_type=type(model).__name__,
        features=getattr(vectorizer, 'max_features', None)
    )

@app.post("/predict", response_model=PredictionResponse)
async def predict(request: PredictionRequest):
    """
    情感预测端点
    
    - **text**: 待分析的文本内容
    - **model_version**: (可选) 指定模型版本
    """
    import time
    
    if model is None or vectorizer is None:
        raise HTTPException(
            status_code=503,
            detail="模型未加载，服务不可用"
        )
    
    start_time = time.time()
    
    try:
        # 文本向量化
        text_tfidf = vectorizer.transform([request.text])
        
        # 预测
        prediction = model.predict(text_tfidf)[0]
        probabilities = model.predict_proba(text_tfidf)[0]
        
        # 计算处理时间
        processing_time = (time.time() - start_time) * 1000
        
        # 确定情感标签
        sentiment = "positive" if prediction == 1 else "negative"
        confidence = float(probabilities[prediction])
        
        # 记录指标
        PREDICTION_COUNTER.labels(sentiment=sentiment).inc()
        PREDICTION_LATENCY.observe(time.time() - start_time)
        
        return PredictionResponse(
            sentiment=sentiment,
            confidence=confidence,
            probabilities={
                "negative": float(probabilities[0]),
                "positive": float(probabilities[1])
            },
            processing_time_ms=processing_time,
            model_version=model_version
        )
        
    except Exception as e:
        logger.error(f"预测失败: {e}")
        raise HTTPException(
            status_code=500,
            detail=f"预测失败: {str(e)}"
        )

@app.post("/predict/batch")
async def predict_batch(texts: list[str]):
    """
    批量预测端点
    
    - **texts**: 待分析的文本列表
    """
    if model is None or vectorizer is None:
        raise HTTPException(
            status_code=503,
            detail="模型未加载，服务不可用"
        )
    
    try:
        # 批量向量化
        texts_tfidf = vectorizer.transform(texts)
        
        # 批量预测
        predictions = model.predict(texts_tfidf)
        probabilities = model.predict_proba(texts_tfidf)
        
        results = []
        for i, (pred, probs) in enumerate(zip(predictions, probabilities)):
            sentiment = "positive" if pred == 1 else "negative"
            results.append({
                "text": texts[i][:100] + "..." if len(texts[i]) > 100 else texts[i],
                "sentiment": sentiment,
                "confidence": float(probs[pred]),
                "probabilities": {
                    "negative": float(probs[0]),
                    "positive": float(probs[1])
                }
            })
        
        return {
            "results": results,
            "count": len(results),
            "model_version": model_version
        }
        
    except Exception as e:
        logger.error(f"批量预测失败: {e}")
        raise HTTPException(
            status_code=500,
            detail=f"批量预测失败: {str(e)}"
        )

@app.get("/metrics")
async def metrics():
    """Prometheus指标端点"""
    return Response(
        content=generate_latest(),
        media_type=CONTENT_TYPE_LATEST
    )

# 错误处理
@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    """全局异常处理"""
    logger.error(f"未处理的异常: {exc}", exc_info=True)
    return JSONResponse(
        status_code=500,
        content={"detail": "内部服务器错误"}
    )

if __name__ == "__main__":
    import uvicorn
    port = int(os.environ.get("PORT", 8000))
    uvicorn.run(app, host="0.0.0.0", port=port)
