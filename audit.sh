#!/bin/bash
# Audit the locally built image BEFORE it is pushed. Fails (exit 1) if anything sensitive is found.
# Usage: bash audit.sh <image>
IMG="$1"
FAIL=0

echo "=== 1. docker history (every layer, full command) ==="
docker history --no-trunc --format '{{.Size}}\t{{.CreatedBy}}' "$IMG"

echo
echo "=== 2. files added in each layer (system dirs summarised) ==="
rm -rf /tmp/audit && mkdir -p /tmp/audit
docker save "$IMG" -o /tmp/audit/img.tar
tar -xf /tmp/audit/img.tar -C /tmp/audit manifest.json
python3 - <<'PY'
import json, tarfile, collections
m = json.load(open('/tmp/audit/manifest.json'))[0]
outer = tarfile.open('/tmp/audit/img.tar')
for layer in m['Layers']:
    f = outer.extractfile(layer)
    t = tarfile.open(fileobj=f)
    names = [n for n in t.getnames() if not n.endswith('/')]
    print(f"\n--- layer {layer[:19]}  ({len(names)} files)")
    quiet = ('usr/', 'var/lib/', 'var/cache/', 'var/log/', 'lib/', 'bin/', 'sbin/', 'opt/venv/', 'opt/searxng/venv/', 'opt/searxng/src/searx/', 'etc/', 'run/')
    top = collections.Counter(n.split('/')[0] + '/' + (n.split('/')[1] if '/' in n else '') for n in names)
    shown = [n for n in names if not n.startswith(quiet)]
    for n in shown[:200]:
        print('   ', n)
    if len(shown) > 200:
        print('    ... and', len(shown) - 200, 'more')
    print('    (system/venv files summarised:', sum(1 for n in names if n.startswith(quiet)), ')')
PY

echo
echo "=== 3. forbidden file names anywhere in the image ==="
docker run --rm --entrypoint bash "$IMG" -c '
find / -xdev \( -path /proc -o -path /sys \) -prune -o \( \
  -iname "creds.py" -o -iname ".env" -o -iname "*.env" -o -iname "*.gguf" -o -iname "ARTEX*" \
  -o -iname "FullAgent*" -o -iname "id_rsa*" -o -iname "id_ed25519*" -o -iname "*.pem" -o -iname "*.key" \
  -o -iname "authorized_keys" -o -iname ".netrc" -o -iname ".git-credentials" -o -iname "serve.sh" \) -print' > /tmp/audit/names.txt
cat /tmp/audit/names.txt
# CA bundles and the like legitimately end in .pem/.key under /etc/ssl, /usr/share, /usr/lib; ignore those
if grep -v -E '^/(etc/ssl|usr/share|usr/lib|etc/ca-certificates|opt/venv/lib|opt/searxng/venv/lib)' /tmp/audit/names.txt | grep -q .; then
  echo "FAIL: forbidden file names found"; FAIL=1
else
  echo "none found (outside system cert/library dirs)"
fi

echo
echo "=== 4. secret patterns ==="
# (a) our own files and config: any key format, including private keys
# (b) the whole filesystem including libraries: token formats only (library test files can contain dummy private keys)
docker run --rm --entrypoint bash "$IMG" -c '
TOK="-e rpa_[A-Za-z0-9]{20,} -e ghp_[A-Za-z0-9]{20,} -e gho_[A-Za-z0-9]{20,} -e github_pat_[A-Za-z0-9_]{20,} -e hf_[A-Za-z0-9]{30,} -e sk-[A-Za-z0-9]{32,} -e AKIA[0-9A-Z]{16}"
grep -rIEl $TOK -e "BEGIN [A-Z ]*PRIVATE KEY" /start.sh /root /home /workspace /tmp /opt --exclude-dir=venv 2>/dev/null
grep -rIEl $TOK / --exclude-dir=proc --exclude-dir=sys --exclude-dir=dev 2>/dev/null' > /tmp/audit/secrets.txt
cat /tmp/audit/secrets.txt
if [ -s /tmp/audit/secrets.txt ]; then echo "FAIL: secret-looking strings found"; FAIL=1; else echo "none found"; fi

echo "=== 5. words key/password/token/secret in files we added (not system or library files) ==="
docker run --rm --entrypoint bash "$IMG" -c '
grep -nIiE "password|passwd|secret|token|api[_-]?key" /start.sh /root /home /workspace /tmp 2>/dev/null || true'
echo "(review the lines above; only start.sh and files under /root are ours)"

echo
echo "=== 6. /workspace and /root contents ==="
docker run --rm --entrypoint bash "$IMG" -c 'ls -la /workspace 2>&1; echo; find /root -type f | head -50'

echo
if [ "$FAIL" = 1 ]; then echo "AUDIT FAILED"; exit 1; fi
echo "AUDIT PASSED"
