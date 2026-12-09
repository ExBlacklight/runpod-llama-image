# Lightweight RunPod image: llama (prebuilt CUDA binary) + Python venv with langgraph etc.
# Contains NO models, NO keys, NO project code. Models and serve.sh come from the /workspace volume.
FROM nvidia/cuda:12.8.1-base-ubuntu24.04

LABEL org.opencontainers.image.source="https://github.com/ExBlacklight/runpod-llama-image"
LABEL org.opencontainers.image.description="llama + langgraph + local SearXNG for RunPod. No models, no secrets."

ENV DEBIAN_FRONTEND=noninteractive
ENV PATH=/opt/venv/bin:/root/.local/bin:$PATH

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl zstd openssh-server python3 python3-venv \
        tmux procps iproute2 git nano \
    && rm -rf /var/lib/apt/lists/*

# llama: the same binary the official installer downloads. Default CUDA arch 86 = A40 / A6000 / 3090.
# (start.sh swaps in the right one at boot if the pod has a different GPU.)
ARG LLAMA_VERSION=b13112
ARG CUDA_ARCH=86
ENV LLAMA_VERSION=${LLAMA_VERSION}
RUN mkdir -p /root/.local/bin \
    && curl -fsSL "https://huggingface.co/buckets/ggml-org/install.sh/resolve/${LLAMA_VERSION}/x86_64/linux/cuda/${CUDA_ARCH}/llama-app.zst" \
       | zstd -d > /root/.local/bin/llama \
    && chmod +x /root/.local/bin/llama \
    && head -c 4 /root/.local/bin/llama | grep -q ELF

# Python libraries
COPY requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt

# SearXNG (local web search for the agents), in its own venv so /opt/venv stays clean.
# Pinned to one commit, downloaded as a tarball (no git history). Runs only on 127.0.0.1:8888.
ARG SEARXNG_COMMIT=41017942909eb759cf3f0ed820d7b8001582ef0a
RUN mkdir -p /opt/searxng/src \
    && curl -fsSL "https://github.com/searxng/searxng/archive/${SEARXNG_COMMIT}.tar.gz" \
       | tar xz --strip-components=1 -C /opt/searxng/src \
    && python3 -m venv /opt/searxng/venv \
    && /opt/searxng/venv/bin/pip install --no-cache-dir -r /opt/searxng/src/requirements.txt \
    && printf 'VERSION_STRING = "pinned-%s"\nVERSION_TAG = "pinned"\nDOCKER_TAG = "pinned"\nGIT_URL = "https://github.com/searxng/searxng"\nGIT_BRANCH = "master"\n' \
       "$(echo ${SEARXNG_COMMIT} | cut -c1-8)" > /opt/searxng/src/searx/version_frozen.py \
    && cd /opt/searxng/src \
    && rm -rf tests docs client utils container searxng_extra .github .git \
    && find /opt/searxng -name __pycache__ -type d -prune -exec rm -rf {} +
COPY searxng/settings.yml /etc/searxng/settings.yml
COPY searxng-start.sh /usr/local/bin/searxng-start.sh

COPY start.sh /start.sh
RUN sed -i 's/\r$//' /start.sh /usr/local/bin/searxng-start.sh \
    && chmod +x /start.sh /usr/local/bin/searxng-start.sh

EXPOSE 8080 22
CMD ["bash", "/start.sh"]
