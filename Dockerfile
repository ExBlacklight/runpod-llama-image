# Lightweight RunPod image: llama (prebuilt CUDA binary) + Python venv with langgraph etc.
# Contains NO models, NO keys, NO project code. Models and serve.sh come from the /workspace volume.
FROM nvidia/cuda:12.8.1-base-ubuntu24.04

LABEL org.opencontainers.image.source="https://github.com/ExBlacklight/runpod-llama-image"
LABEL org.opencontainers.image.description="llama + langgraph runtime for RunPod. No models, no secrets."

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

COPY start.sh /start.sh
RUN sed -i 's/\r$//' /start.sh && chmod +x /start.sh

EXPOSE 8080 22
CMD ["bash", "/start.sh"]
