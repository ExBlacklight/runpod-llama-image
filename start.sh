#!/bin/bash
# Container entry point for the RunPod pod. Starts ssh, starts the model server, stays alive.
# The model and serve.sh live on the /workspace volume, not in this image.

MODEL="${1:-qwen}"
LOG=/tmp/serve.log

# --- ssh (RunPod passes your public key in PUBLIC_KEY) ---
if [ -n "$PUBLIC_KEY" ]; then
    mkdir -p /root/.ssh
    echo "$PUBLIC_KEY" >> /root/.ssh/authorized_keys
    chmod 700 /root/.ssh
    chmod 600 /root/.ssh/authorized_keys
fi
ssh-keygen -A > /dev/null
mkdir -p /run/sshd
/usr/sbin/sshd

# --- make sure llama matches this pod's GPU (image ships the A40 / sm_86 build) ---
CAP=$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader 2>/dev/null | head -1 | tr -d '.')
case "$CAP" in
    75|80|89|90|100|120)
        echo "[start.sh] GPU is sm_$CAP, fetching matching llama build"
        curl -fsSL "https://huggingface.co/buckets/ggml-org/install.sh/resolve/${LLAMA_VERSION}/x86_64/linux/cuda/${CAP}/llama-app.zst" \
            | zstd -d > /tmp/llama.new \
            && chmod +x /tmp/llama.new && mv /tmp/llama.new /root/.local/bin/llama
        ;;
esac

# --- SearXNG (local web search on 127.0.0.1:8888). Can never block the model: it is started in the
#     background and its failure is only logged. Set SEARXNG_DISABLE=1 to skip it. Log: /var/log/searxng.log ---
SEARXNG_PID=""
if [ "$SEARXNG_DISABLE" != "1" ] && [ -x /usr/local/bin/searxng-start.sh ]; then
    ( /usr/local/bin/searxng-start.sh || true ) &
    SEARXNG_PID=$!
fi

# --- model server ---
if [ ! -f /workspace/serve.sh ]; then
    echo "[start.sh] /workspace/serve.sh not found. Is the network volume attached at /workspace?"
    echo "[start.sh] Staying alive so you can ssh in and look."
else
    echo "[start.sh] starting: bash /workspace/serve.sh $MODEL (log: $LOG)"
    bash /workspace/serve.sh "$MODEL" > "$LOG" 2>&1 &

    for i in $(seq 1 120); do
        if curl -sf http://localhost:8080/health > /dev/null; then
            echo "[start.sh] model server is up on port 8080"
            break
        fi
        sleep 5
    done
fi

# --- report SearXNG (it had the whole model start time to come up) ---
[ -n "$SEARXNG_PID" ] && wait "$SEARXNG_PID" 2>/dev/null
[ -n "$SEARXNG_PID" ] && tail -n 1 /var/log/searxng.log 2>/dev/null

# --- stay alive ---
sleep infinity
