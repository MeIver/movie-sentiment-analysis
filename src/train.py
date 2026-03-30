import pandas as pd
import os
import re
import argparse
from sklearn.model_selection import train_test_split
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report
import joblib

def download_dataset():
    """Download IMDB dataset if not exists"""
    import kagglehub
    path = kagglehub.dataset_download("lakshmi25npathi/imdb-dataset-of-50k-movie-reviews")
    files = os.listdir(path)
    for file in files:
        if file.endswith('.csv'):
            return os.path.join(path, file)
    raise FileNotFoundError("Could not find dataset file")

def simple_cleaner(text):
    text = re.sub(r'<[^>]+>', '', text)
    text = text.lower()
    return text

def main():
    parser = argparse.ArgumentParser(description='Train sentiment analysis model')
    parser.add_argument('--data-path', type=str, help='Path to dataset CSV file')
    parser.add_argument('--model-dir', type=str, default='models', help='Directory to save models')
    parser.add_argument('--download', action='store_true', help='Download dataset from Kaggle')
    args = parser.parse_args()

    print("=== 基线模型训练脚本启动 ===")

    BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    
    if args.download:
        DATA_PATH = download_dataset()
    elif args.data_path:
        DATA_PATH = args.data_path
    else:
        DATA_PATH = os.path.join(BASE_DIR, 'data', 'IMDB Dataset.csv')
    
    MODEL_DIR = args.model_dir if args.model_dir.startswith('/') else os.path.join(BASE_DIR, args.model_dir)
    MODEL_PATH = os.path.join(MODEL_DIR, 'baseline_model.joblib')
    VECTORIZER_PATH = os.path.join(MODEL_DIR, 'tfidf_vectorizer.joblib')

    os.makedirs(MODEL_DIR, exist_ok=True)

    print(f"加载数据从: {DATA_PATH}")
    df = pd.read_csv(DATA_PATH)

    print("开始预处理文本...")
    df['review_cleaned'] = df['review'].apply(simple_cleaner)

    df['sentiment_encoded'] = df['sentiment'].apply(lambda x: 1 if x == 'positive' else 0)

    print("划分训练集和测试集...")
    X = df['review_cleaned']
    y = df['sentiment_encoded']

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )

    print(f"训练集大小: {len(X_train)}, 测试集大小: {len(X_test)}")

    print("开始 TF-IDF 特征提取...")
    vectorizer = TfidfVectorizer(max_features=5000, stop_words='english')
    X_train_tfidf = vectorizer.fit_transform(X_train)
    X_test_tfidf = vectorizer.transform(X_test)

    print("特征提取完成。")

    print("开始训练逻辑回归模型...")
    model = LogisticRegression(solver='liblinear', random_state=42)
    model.fit(X_train_tfidf, y_train)

    print("模型训练完成。")

    print("开始评估模型...")
    y_pred = model.predict(X_test_tfidf)

    accuracy = accuracy_score(y_test, y_pred)
    report = classification_report(y_test, y_pred, target_names=['Negative', 'Positive'])

    print("\n--- 模型评估结果 ---")
    print(f"准确率 (Accuracy): {accuracy:.4f}")
    print("分类报告 (Classification Report):")
    print(report)
    print("---------------------\n")

    print(f"保存模型到: {MODEL_PATH}")
    joblib.dump(model, MODEL_PATH)

    print(f"保存 TF-IDF Vectorizer 到: {VECTORIZER_PATH}")
    joblib.dump(vectorizer, VECTORIZER_PATH)

    print("=== 脚本执行完毕 ===")

if __name__ == "__main__":
    main()
