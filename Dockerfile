FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    openssh-client \
    iproute2 \
    procps \
    passwd \
    findutils \
    jq \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd -g 1000 linuxguard \
    && useradd -m -u 1000 -g 1000 -s /bin/bash linuxguard

WORKDIR /app

COPY backend/ ./backend/
COPY auditor/ ./auditor/
COPY frontend/dist/ ./frontend/dist/
COPY start.sh ./

RUN chmod +x start.sh auditor/linuxguard.sh \
    && mkdir -p /app/data \
    && chown linuxguard:linuxguard /app/data

USER linuxguard

EXPOSE 8000

CMD ["python3", "backend/server.py", "--host", "0.0.0.0", "--port", "8000", "--data", "/app/data"]

