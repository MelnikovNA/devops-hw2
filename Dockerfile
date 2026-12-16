FROM python:3.11-slim AS build
WORKDIR /app
# Development headers are used to compile psycopg2 and mysqlclient.
# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       gcc libc6-dev libpq-dev default-libmysqlclient-dev pkg-config \
    && rm -rf /var/lib/apt/lists/* \
    && python -m venv /venv
COPY requirements.txt .
RUN /venv/bin/pip install --no-cache-dir -r requirements.txt

FROM python:3.11-slim
WORKDIR /app
# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends libpq5 libmariadb3 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /venv /venv
COPY app.py .
ARG VERSION=5.0
RUN printf '%s\n' "$VERSION" > /app/VERSION
LABEL org.opencontainers.image.authors="melnikov-10"
ENV PATH="/venv/bin:$PATH" PYTHONDONTWRITEBYTECODE=1
EXPOSE 5010
STOPSIGNAL SIGINT
CMD ["python", "app.py"]
