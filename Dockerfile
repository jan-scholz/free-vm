FROM python:3.13-slim
COPY --from=ghcr.io/astral-sh/uv:0.14 /uv /usr/local/bin/uv
WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project
COPY src src
RUN uv sync --frozen --no-dev \
 && useradd --uid 10001 --no-create-home app \
 && mkdir /data && chown app /data
ENV DB_PATH=/data/scores.db
USER app
# --host :: because the VM is IPv6 only
CMD [".venv/bin/uvicorn", "highscore.main:create_app", "--factory", \
     "--host", "::", "--port", "443", \
     "--ssl-certfile", "/certs/origin.pem", "--ssl-keyfile", "/certs/origin.key"]
