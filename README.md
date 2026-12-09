# runpod-llama-image

Public Docker image for RunPod: `llama` + Python venv (langgraph, duckdb, requests, ddgs) + a local SearXNG web search.
No models, no keys, no project code. The model and `serve.sh` come from the `/workspace` network volume.

Image: `ghcr.io/exblacklight/runpod-llama:latest`
Pod start command: `bash /start.sh`

Built by GitHub Actions (`.github/workflows/build.yml`). Run it again from the repo's Actions tab.
The build audits the image, smoke-tests SearXNG, and only then pushes.

## SearXNG (local web search)

Starts by itself with the pod, on `127.0.0.1:8888` (inside the pod only, never public).
Its own venv is `/opt/searxng/venv`; your `/opt/venv` is untouched. A new random secret key is made at every start.

Check it (inside the pod):

    curl -s "http://127.0.0.1:8888/search?q=langgraph&format=json" | python3 -c "import sys,json; print(len(json.load(sys.stdin)['results']))"

Log:

    tail -f /var/log/searxng.log

Restart it:

    pkill -f searx.webapp; searxng-start.sh

Skip it (set this env var on the pod): `SEARXNG_DISABLE=1`

Engines: duckduckgo, brave, bing, wikipedia, github, stackoverflow, arxiv (edit `searxng/settings.yml` and rebuild).
SearXNG version is pinned by `SEARXNG_COMMIT` in the `Dockerfile`.
