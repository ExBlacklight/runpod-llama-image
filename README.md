# runpod-llama-image

Public Docker image for RunPod: `llama` + Python venv (langgraph, duckdb, requests, ddgs).
No models, no keys, no project code. The model and `serve.sh` come from the `/workspace` network volume.

Image: `ghcr.io/exblacklight/runpod-llama:latest`
Pod start command: `bash /start.sh`

Built by GitHub Actions (`.github/workflows/build.yml`). Run it again from the repo's Actions tab.
