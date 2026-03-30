# 多阶段构建：阶段1 - 训练环境
FROM python:3.11-slim as trainer

# 设置工作目录
WORKDIR /app

# 安装系统依赖
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

# 复制依赖文件
COPY requirements.txt .

# 安装Python依赖
RUN pip install --no-cache-dir -r requirements.txt

# 复制源代码
COPY src/ ./src/

# 创建模型目录
RUN mkdir -p /app/models

# 训练模型（构建时执行）
# 注意：实际项目中，数据应该通过卷挂载或从对象存储获取
# 这里假设数据在构建上下文中可用
COPY data/ ./data/ 2>/dev/null || echo "数据目录不存在，将在运行时挂载"

# 阶段2 - 生产环境（推理服务）
FROM python:3.11-slim as production

# 设置环境变量
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_ENV=production \
    MODEL_PATH=/app/models \
    PORT=8000

# 创建非root用户
RUN groupadd -r appuser && useradd -r -g appuser appuser

# 设置工作目录
WORKDIR /app

# 安装系统依赖（最小化）
RUN apt-get update && apt-get install -y --no-install-recommends \
    libgomp1 \
    && rm -rf /var/lib/apt/lists/* \
    && apt-get clean

# 复制依赖文件并安装
COPY requirements.txt .
RUN pip install --no-cache-dir --no-compile -r requirements.txt && \
    pip install --no-cache-dir fastapi uvicorn[standard]

# 复制应用代码
COPY src/ ./src/
COPY inference/ ./inference/

# 从训练阶段复制模型文件
COPY --from=trainer /app/models/ ./models/

# 创建必要的目录并设置权限
RUN mkdir -p /app/logs /app/models && \
    chown -R appuser:appuser /app

# 切换到非root用户
USER appuser

# 暴露端口
EXPOSE 8000

# 健康检查
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')" || exit 1

# 启动命令
CMD ["uvicorn", "inference.api:app", "--host", "0.0.0.0", "--port", "8000"]
