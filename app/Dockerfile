FROM python:3.12-slim AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM python:3.12-slim AS runtime
RUN groupadd --gid 1001 app && useradd --uid 1001 --gid app appuser
WORKDIR /app
COPY --from=builder /install /usr/local
COPY --chown=appuser:app main.py .
ENV PYTHONUNBUFFERED=1 PORT=8080
USER appuser
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s CMD python -c \
  "import urllib.request; urllib.request.urlopen('http://localhost:8080/health/live')"
CMD ["gunicorn","--bind","0.0.0.0:8080","--workers","2","--threads","4","main:app"]
