from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
import joblib
import os
import re

app = FastAPI(
    title="Movie Sentiment Analysis API",
    description="A REST API for movie review sentiment analysis using Scikit-learn",
    version="1.0.0"
)

BASE_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MODEL_DIR = os.path.join(BASE_DIR, 'models')
MODEL_PATH = os.path.join(MODEL_DIR, 'baseline_model.joblib')
VECTORIZER_PATH = os.path.join(MODEL_DIR, 'tfidf_vectorizer.joblib')

model = None
vectorizer = None

class ReviewRequest(BaseModel):
    review: str

class PredictionResponse(BaseModel):
    sentiment: str
    confidence: float
    review: str

def simple_cleaner(text):
    text = re.sub(r'<[^>]+>', '', text)
    text = text.lower()
    return text

@app.on_event("startup")
async def load_model():
    global model, vectorizer
    try:
        if os.path.exists(MODEL_PATH) and os.path.exists(VECTORIZER_PATH):
            model = joblib.load(MODEL_PATH)
            vectorizer = joblib.load(VECTORIZER_PATH)
            app.state.model_loaded = True
        else:
            app.state.model_loaded = False
    except Exception as e:
        app.state.model_loaded = False
        print(f"Error loading model: {e}")

@app.get("/health")
async def health_check():
    return {
        "status": "healthy",
        "model_loaded": getattr(app.state, 'model_loaded', False),
        "version": "1.0.0"
    }

@app.post("/predict", response_model=PredictionResponse)
async def predict_sentiment(request: ReviewRequest):
    if not model or not vectorizer:
        raise HTTPException(status_code=503, detail="Model not loaded. Please train the model first.")
    
    try:
        cleaned_text = simple_cleaner(request.review)
        text_vectorized = vectorizer.transform([cleaned_text])
        prediction = model.predict(text_vectorized)[0]
        probabilities = model.predict_proba(text_vectorized)[0]
        confidence = float(max(probabilities))
        sentiment = "positive" if prediction == 1 else "negative"
        
        return {
            "sentiment": sentiment,
            "confidence": confidence,
            "review": request.review
        }
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Prediction error: {str(e)}")

@app.get("/")
async def root():
    return {
        "message": "Movie Sentiment Analysis API",
        "docs": "/docs",
        "health": "/health"
    }
