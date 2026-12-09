#!/bin/bash
# Start SearXNG in the background on 127.0.0.1:8888 and wait for it (max 30 s).
# Never fails the caller: if SearXNG does not come up, it only writes a line to the log and returns 1.
# A new random secret key is made at every start; it is never stored in the image.
LOG=/var/log/searxng.log
mkdir -p /var/log
export SEARXNG_SECRET="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
export SEARXNG_SETTINGS_PATH=/etc/searxng/settings.yml
export PYTHONPATH=/opt/searxng/src

cd /opt/searxng/src && nohup /opt/searxng/venv/bin/python -m searx.webapp >> "$LOG" 2>&1 &

for i in $(seq 1 30); do
    if curl -sf -m 2 http://127.0.0.1:8888/healthz > /dev/null; then
        echo "[searxng-start.sh] SearXNG is up on 127.0.0.1:8888" | tee -a "$LOG"
        exit 0
    fi
    sleep 1
done
echo "[searxng-start.sh] SearXNG did not answer within 30 s (see $LOG). Continuing without it." | tee -a "$LOG"
exit 1
