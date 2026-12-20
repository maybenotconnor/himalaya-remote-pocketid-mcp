# syntax=docker/dockerfile:1
#
# One container: Himalaya (mail), ortie (OAuth tokens) and a FastMCP gateway
# that serves every Himalaya account over streamable HTTP behind PocketID OAuth.

ARG ORTIE_VERSION=2.3.0
ARG ORTIE_SHA256=1b421f28cb2bc7e6acfe964df548d568ddbab359bc791c43e5c4f7b091910f10
ARG FASTMCP_VERSION=4.1.6

# ---------------------------------------------------------------------------
# Himalaya: the latest release, as Pimalaya's prebuilt static binary.
# ADD fetches the file on every build and keeps the cached layer only while the
# file is unchanged, so each `docker compose build` picks up a new release.
FROM alpine:3 AS himalaya
ADD https://github.com/pimalaya/himalaya/releases/latest/download/himalaya.x86_64-linux.tgz /tmp/himalaya.tgz
RUN tar -xzf /tmp/himalaya.tgz -C /usr/local/bin himalaya \
 && /usr/local/bin/himalaya --version

# ---------------------------------------------------------------------------
FROM alpine:3 AS ortie
ARG ORTIE_VERSION
ARG ORTIE_SHA256
RUN apk add --no-cache curl \
 && curl -sSfL -o /tmp/ortie.tgz \
      "https://github.com/pimalaya/ortie/releases/download/v${ORTIE_VERSION}/ortie.x86_64-linux.tgz" \
 && echo "${ORTIE_SHA256}  /tmp/ortie.tgz" | sha256sum -c - \
 && tar -xzf /tmp/ortie.tgz -C /usr/local/bin ortie \
 && /usr/local/bin/ortie --version

# ---------------------------------------------------------------------------
FROM python:3.13-slim
ARG FASTMCP_VERSION

RUN pip install --no-cache-dir "fastmcp==${FASTMCP_VERSION}" \
 && useradd --system --uid 10001 --home-dir /data --shell /usr/sbin/nologin himalaya \
 && mkdir -p /data/ortie /data/oauth /config \
 && chown -R himalaya:himalaya /data

COPY --from=himalaya /usr/local/bin/himalaya /usr/local/bin/himalaya
COPY --from=ortie /usr/local/bin/ortie /usr/local/bin/ortie
COPY server.py /app/server.py
COPY himalaya-login /usr/local/bin/himalaya-login
RUN chmod 0755 /usr/local/bin/himalaya-login

ENV HIMALAYA_CONFIG=/config/himalaya.toml \
    ORTIE_CONFIG=/config/ortie.toml \
    HOME=/data \
    PYTHONUNBUFFERED=1

USER himalaya
WORKDIR /data
VOLUME ["/data"]
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=4)"

CMD ["python", "/app/server.py"]
