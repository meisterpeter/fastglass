# Stage 1: Build Vite/React/WebGL2 frontend (server-backed mode)
FROM node:22-alpine AS frontend-build
RUN apk add --no-cache git
WORKDIR /app/frontend
COPY frontend/package.json ./
RUN npm install --no-audit --no-fund
COPY frontend/ ./
RUN npm run build

# Stage 2: Lightweight Python 3.12 FastAPI tile server + static frontend
FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    FASTGLASS_ROOT=/data \
    FASTGLASS_STATIC_DIR=/app/frontend/dist \
    FASTGLASS_UPLOAD_DIR=/cache/uploads \
    FASTGLASS_GENOME_CACHE=/cache/genomes

WORKDIR /app

RUN pip install --no-cache-dir \
    "fastapi>=0.115.0" \
    "uvicorn[standard]>=0.32.0" \
    "h5py>=3.12.0" \
    "numpy>=2.0.0" \
    "pydantic>=2.9.0" \
    "python-multipart>=0.0.12" \
    "pybigtools>=0.2.0"

COPY backend/fastglass /app/fastglass
COPY --from=frontend-build /app/frontend/dist /app/frontend/dist

RUN mkdir -p /data /cache/uploads /cache/genomes

EXPOSE 8765

CMD ["uvicorn", "fastglass.main:app", "--host", "0.0.0.0", "--port", "8765", "--proxy-headers", "--forwarded-allow-ips=*"]
