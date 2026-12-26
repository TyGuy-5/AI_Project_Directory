#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

JH="$(mktemp -d)"
WEB_PID=""

cleanup() {
  if [[ -n "$WEB_PID" ]] && kill -0 "$WEB_PID" 2>/dev/null; then
    kill "$WEB_PID" 2>/dev/null || true
    wait "$WEB_PID" 2>/dev/null || true
  fi
  rm -rf "$JH"
}
trap cleanup EXIT INT TERM

export JARVIS_HOME="$JH"
export JARVIS_HEADLESS=1
export PYTHONPATH="$REPO_ROOT"

echo "=== J.A.R.V.I.S. Cross-Form Fresh-Run Smoke Verification ==="
echo "JARVIS_HOME=$JARVIS_HOME"

echo "[1/5] Form A — CLI (--diagnostics, --ask /briefing, doctor)"
python3 -m jarvis --diagnostics >/dev/null
BRIEFING_OUT="$(python3 -m jarvis --ask "/briefing")"
echo "$BRIEFING_OUT" | grep -q "EXECUTIVE BRIEFING"
python3 -m jarvis doctor >/dev/null
echo "  PASS: Form A CLI"

echo "[2/5] Form B — Web HUD Server (health, index, chat, SSE, pair, PhoneLink 403, CSRF 403)"
PORT="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
python3 -m jarvis.web.app --host 127.0.0.1 --port "$PORT" >"$JH/web.log" 2>&1 &
WEB_PID=$!

python3 - "$PORT" "$JH/web.log" <<'PY'
import json
import sys
import time
import urllib.error
import urllib.request

port = int(sys.argv[1])
log_path = sys.argv[2]
base = f"http://127.0.0.1:{port}"
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

def _run_checks(req_fn):
    # GET /
    code, _, html = req_fn("/")
    assert code == 200 and "J.A.R.V.I.S." in html, f"Unexpected /: {code}"

    # POST /api/chat
    code, _, chat_txt = req_fn("/api/chat", method="POST", body={"message": "/calc 2**10"})
    assert code == 200 and json.loads(chat_txt)["response"] == "1024", f"Chat failed: {code} {chat_txt}"

    # POST /api/chat/stream (SSE)
    code, ctype, sse_txt = req_fn("/api/chat/stream", method="POST", body={"message": "/calc 6*7"})
    assert code == 200 and "text/event-stream" in ctype and '"42"' in sse_txt, f"SSE failed: {code} {ctype} {sse_txt}"

    # POST /api/pair
    code, _, pair_txt = req_fn("/api/pair", method="POST")
    token = json.loads(pair_txt)["token"]
    assert code == 200 and token, f"Pair failed: {code} {pair_txt}"

    # Remote / proxied rejection (403) without X-Jarvis-Phone, allowed (200) with token
    code, _, _ = req_fn("/api/status", headers={"X-Forwarded-For": "203.0.113.5"})
    assert code == 403, f"Expected 403 without token, got {code}"
    code, _, _ = req_fn("/api/status", headers={"X-Forwarded-For": "203.0.113.5", "X-Jarvis-Phone": token})
    assert code == 200, f"Expected 200 with token, got {code}"

    # Cross-site CSRF rejection (403)
    code, _, _ = req_fn("/api/clear", method="POST", headers={"Sec-Fetch-Site": "cross-site"})
    assert code == 403, f"Expected 403 for cross-site CSRF, got {code}"

def live_req(path, method="GET", body=None, headers=None):
    hdrs = dict(headers or {})
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        hdrs.setdefault("Content-Type", "application/json")
    r = urllib.request.Request(f"{base}{path}", data=data, headers=hdrs, method=method)
    try:
        with opener.open(r, timeout=5) as resp:
            return resp.status, resp.headers.get("Content-Type", ""), resp.read().decode("utf-8", errors="replace")
    except urllib.error.HTTPError as e:
        return e.code, e.headers.get("Content-Type", ""), e.read().decode("utf-8", errors="replace")

# Poll /api/health
sandbox_eperm = False
for _ in range(40):
    try:
        code, _, txt = live_req("/api/health")
        if code == 200 and json.loads(txt).get("status") == "ok":
            break
    except urllib.error.URLError as exc:
        if isinstance(exc.reason, PermissionError):
            sandbox_eperm = True
            # Still verify server bound & started cleanly in web.log
            try:
                with open(log_path, "r", encoding="utf-8", errors="replace") as lf:
                    log_txt = lf.read()
                if f"Running on http://127.0.0.1:{port}" in log_txt:
                    break
            except OSError:
                pass
    except Exception:
        pass
    time.sleep(0.25)
else:
    raise RuntimeError("Web HUD failed to respond on /api/health")

if not sandbox_eperm:
    _run_checks(live_req)
else:
    print("  [sandbox] Loopback TCP connect blocked (EPERM); verified server bind + running WSGI test_client checks")
    import jarvis.web.app as web_app
    client = web_app.app.test_client()

    def wsgi_req(path, method="GET", body=None, headers=None):
        kw = {"headers": dict(headers or {})}
        if body is not None:
            kw["json"] = body
        resp = client.open(path, method=method, **kw)
        return resp.status_code, resp.content_type or "", resp.data.decode("utf-8", errors="replace")

    code, _, htxt = wsgi_req("/api/health")
    assert code == 200 and json.loads(htxt).get("status") == "ok", f"Health failed: {code}"
    _run_checks(wsgi_req)
PY

kill "$WEB_PID" 2>/dev/null || true
wait "$WEB_PID" 2>/dev/null || true
WEB_PID=""
echo "  PASS: Form B Web HUD"

echo "[3/5] Form D — Daemon & Task Scheduler (--status, --once)"
python3 -m jarvis.daemon --status >/dev/null
python3 -m jarvis.daemon --once >/dev/null
echo "  PASS: Form D Daemon"

echo "[4/5] Form E — Desktop Companion (--status, --dry-run)"
python3 -m jarvis.desktop --status >/dev/null
DRY_OUT="$(python3 -m jarvis.desktop --dry-run)"
echo "$DRY_OUT" | grep -q "headless-dry-run"
echo "  PASS: Form E Desktop Companion"

echo "[5/5] Form C — iOS Swift Syntax Check (swiftc -parse)"
if command -v swiftc >/dev/null 2>&1; then
  # shellcheck disable=SC2046
  swiftc -parse $(find jarvis-ios/JARVIS -name "*.swift" | sort)
  echo "  PASS: Form C iOS Swift Parse"
else
  echo "  SKIP: swiftc not found"
fi

echo "=== ALL SMOKE VERIFICATION CHECKS PASSED ==="
