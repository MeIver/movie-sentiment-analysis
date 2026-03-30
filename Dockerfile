FROM python:3.11-slim-bookworm AS builder

WORKDIR /app

COPY requirements.txt .

RUN pip install --no-cache-dir --user -r requirements.txt

FROM python:3.11-slim-bookworm AS runtime

WORKDIR /app

RUN groupadd -r appgroup && useradd -r -g appgroup appuser

COPY --from=builder /root/.local /home/appuser/.local

ENV PATH=/home/appuser/.local/bin:$PATH
ENV PYTHONUNBUFFERED=1
ENV PYTHONDONTWRITEBYTECODE=1

COPY src/ ./src/
COPY notebooks/ ./notebooks/

RUN mkdir -p /app/data /app/models && chown -R appuser:appgroup /app

USER appuser

VOLUME ["/app/data", "/app/models"]

HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD python -c "import sklearn; print('healthy')" || exit 1

ENTRYPOINT ["python", "-m", "src.train_baseline"]
