#!/usr/bin/env python3
"""Run the Cove v3 prompt queue through the Antigravity CLI (agy), one prompt at a time.

  python3 tool/run_queue.py run            start, or continue where it stopped
  python3 tool/run_queue.py status         show where the queue stands
  python3 tool/run_queue.py ack V3.1h      you finished the manual step before V3.1h
  python3 tool/run_queue.py retry V3.1h    put a failed prompt back in the queue
  python3 tool/run_queue.py stop           finish the current prompt, then stop
  python3 tool/run_queue.py dashboard      write and open the live page (build/queue/dashboard.html)
  python3 tool/run_queue.py go             carry on after a review pause (the runner waits for it)

Settings: product/queue.json. State: build/queue/state.json. Raw agy output: build/queue/logs/.
Each prompt writes build/reports/<id>.md (rule 11). The runner never pushes and never commits
itself: the prompts commit, and the runner checks that a new commit exists.

Environment (all optional):
  AGY_FLAGS       default "--dangerously-skip-permissions --model gemini-4-carbon-high" (--mode auto is not available on this account; the effort is part of the model id).
  AGENT           "agy" (default) or "claude". With claude the prompts run through Claude Code (`claude -p`),
                  signed in to whichever Claude account you choose; Figma comes from tool/figma-mcp.json.
  CLAUDE_FLAGS    default "--dangerously-skip-permissions --strict-mcp-config --mcp-config tool/figma-mcp.json" (strict: no other connectors load); add e.g. "--model sonnet"
  PRINT_TIMEOUT   agy time limit per attempt, default 90m
  WAIT_QUOTA      seconds to wait after a quota stop when agy gives no reset time, default 1800
  HOLD_UNTIL      ISO time (IST if no zone), e.g. 2026-12-08T23:38:44. Until then the runner does not call agy at all
                  (no tries, no quota loop), then carries on as usual. Use it when you know the quota reset time.
  WAIT_NET        seconds to wait after a network error, default 120
  NTFY_TOPIC      if set, also push each notification to https://ntfy.sh/<topic>
"""
import argparse
import datetime as dt
import json
import os
import re
import shlex
import shutil
import socket
import subprocess
import sys
import time
import urllib.request
from urllib.parse import urlparse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
QFILE = os.path.join(ROOT, "product", "queue.json")
QDIR = os.path.join(ROOT, "build", "queue")
LOGS = os.path.join(QDIR, "logs")
REPORTS = os.path.join(ROOT, "build", "reports")
STATE = os.path.join(QDIR, "state.json")
STOP = os.path.join(QDIR, "STOP")
DASH = os.path.join(QDIR, "dashboard.html")
GO = os.path.join(QDIR, "GO")
PAUSE_WAIT_HOURS = float(os.environ.get("PAUSE_WAIT_HOURS", "12"))
IST = dt.timezone(dt.timedelta(hours=5, minutes=30))

AGY = os.environ.get("AGY_BIN", "agy")
AGY_FLAGS = shlex.split(os.environ.get("AGY_FLAGS", "--dangerously-skip-permissions --model gemini-4-carbon-high"))
PRINT_TIMEOUT = os.environ.get("PRINT_TIMEOUT", "90m")
AGENT = os.environ.get("AGENT", "agy").strip().lower()
if AGENT not in ("agy", "claude"):
    sys.exit("AGENT must be agy or claude, not %r" % AGENT)
CLAUDE_BIN = os.environ.get("CLAUDE_BIN", "claude")
CLAUDE_FLAGS = shlex.split(os.environ.get(
    "CLAUDE_FLAGS", "--dangerously-skip-permissions --strict-mcp-config --mcp-config tool/figma-mcp.json"))
HARD_TIMEOUT = int(os.environ.get("HARD_TIMEOUT", str(4 * 3600)))
MAX_ATTEMPTS = int(os.environ.get("MAX_ATTEMPTS", "4"))
MAX_WAITS = int(os.environ.get("MAX_WAITS", "24"))
WAIT_QUOTA = int(os.environ.get("WAIT_QUOTA", "1800"))
HOLD_UNTIL_RAW = os.environ.get("HOLD_UNTIL", "").strip()
HOLD_BUFFER = 30  # seconds after the stated reset before the first try
WAIT_NET = int(os.environ.get("WAIT_NET", "120"))
FIGMA_URL = os.environ.get("FIGMA_MCP_URL", "http://127.0.0.1:3845/mcp")

SUFFIX = (
    "\n\nRunner notes: finish by writing your final report to build/reports/{id}.md. "
    "Its first four lines must be exactly: "
    "STATUS: green or red / COMMIT: <short hash or none> / TESTS: <passing test count> / "
    "NOTES: <one line: anything Saba must decide, or none>. "
    "Put the full report below those lines. Do not push to any remote."
)
RESUME = (
    "Continue prompt {id}. An earlier attempt was interrupted. Run git status and git log first "
    "to see what is already done, finish only the remaining steps, run tool/check.sh, commit, "
    "and write build/reports/{id}.md as before."
)
QUOTA = re.compile(
    r"quota|rate.?limit|resource.?exhausted|usage limit|too many requests|\b429\b|exceeded|capacity", re.I)
NET = re.compile(
    r"econn|etimedout|timed out|network|connection (reset|refused|closed|error)|unreachable|offline|"
    r"no such host|\bdns\b|\btls\b|\b50[234]\b|temporarily unavailable|\beof\b", re.I)


def now():
    return dt.datetime.now(IST).isoformat(timespec="seconds")


def load(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2)
    os.replace(tmp, path)


def git(*args, strip=True):
    r = subprocess.run(["git"] + list(args), cwd=ROOT, capture_output=True, text=True)
    return r.stdout.strip() if strip else r.stdout


def render_dashboard(d):
    """Write build/queue/dashboard.html: a self-refreshing page showing the queue. Local file only."""
    from html import escape as e
    q = load(QFILE, {"items": []})
    items = d.get("items", {})
    r = d.get("runner", {})
    icon = {"done": "\u2713", "running": "\u25b6", "needs-you": "!", "queued": "\u00b7", "failed": "\u2717"}
    colour = {"done": "#3f7a2a", "running": "#165695", "needs-you": "#b3430f", "failed": "#b3430f", "queued": "#9a9a96"}
    rows, done, total_tokens = [], 0, 0
    for item in q.get("items", []):
        it = items.get(item["id"], {})
        stt = it.get("status", "queued")
        done += stt == "done"
        total_tokens += it.get("tokens") or 0
        when = (it.get("doneAt") or it.get("startedAt") or "")[11:16]
        note = it.get("note") or ""
        rows.append(
            "<tr><td style='color:%s;font-weight:700'>%s</td><td><b>%s</b></td><td>%s</td><td>%s</td>"
            "<td class=m>%s</td><td class=m>%s</td><td class=m>%s</td><td class=n>%s</td></tr>" % (
                colour.get(stt, "#111"), icon.get(stt, "?"), e(item["id"]), e(item.get("title", "")), e(stt),
                e(it.get("commit") or ""), it.get("tests") or "", e(when), e(note)))
    n = len(q.get("items", []))
    head = "%s %s" % (r.get("status", "never run"), r.get("reason", ""))
    html = (
        "<!doctype html><meta charset=utf-8><meta http-equiv=refresh content=10>"
        "<title>Cove queue: %d of %d done</title>"
        "<style>body{font:15px Urbanist,system-ui,sans-serif;background:#e8e8e8;color:#111;margin:24px}"
        "h1{font-size:26px;margin:0 0 4px}.s{color:#5f5f5f;margin-bottom:16px}"
        "table{border-collapse:collapse;background:#fff;border-radius:14px;overflow:hidden;width:100%%}"
        "td{padding:8px 12px;border-bottom:1px solid #d0d0cd;vertical-align:top}"
        ".m{font-family:'Space Mono',ui-monospace,monospace;font-size:13px}.n{color:#5f5f5f;max-width:420px}"
        ".bar{height:8px;background:#d0d0cd;border-radius:4px;margin:8px 0 16px}"
        ".bar i{display:block;height:8px;background:#3f7a2a;border-radius:4px;width:%d%%}</style>"
        "<h1>Cove v3 queue: %d of %d done</h1>"
        "<div class=s>Runner: %s &middot; updated %s &middot; tokens used %s &middot; refreshes every 10 s</div>"
        "<div class=bar><i></i></div>"
        "<table>%s</table>"
    ) % (done, n, int(100 * done / n) if n else 0, done, n, e(head.strip()), e(d.get("updatedAt", "")),
         format(total_tokens, ","), "".join(rows))
    os.makedirs(QDIR, exist_ok=True)
    tmp = DASH + ".tmp"
    with open(tmp, "w") as f:
        f.write(html)
    os.replace(tmp, DASH)


class State:
    def __init__(self):
        self.d = load(STATE, {})
        self.d.setdefault("items", {})
        self.d.setdefault("runner", {})

    def item(self, id):
        return self.d["items"].setdefault(id, {"status": "queued", "attempts": 0})

    def set(self, id, **kw):
        self.item(id).update(kw)
        self.flush()

    def runner(self, status, reason=""):
        self.d["runner"] = {"status": status, "reason": reason, "pid": os.getpid(), "at": now()}
        self.flush()

    def flush(self):
        self.d["updatedAt"] = now()
        save(STATE, self.d)
        try:
            render_dashboard(self.d)
        except Exception:
            pass  # the page is a convenience; never let it stop the queue


def notify(title, msg):
    print("[%s] %s: %s" % (now(), title, msg), flush=True)
    if sys.platform == "darwin":
        try:
            script = "display notification %s with title %s" % (
                json.dumps(msg, ensure_ascii=False), json.dumps(title, ensure_ascii=False))
            subprocess.run(["osascript", "-e", script], timeout=10, capture_output=True)
        except Exception:
            pass
    topic = os.environ.get("NTFY_TOPIC")
    if topic:
        try:
            req = urllib.request.Request(
                "https://ntfy.sh/" + topic, data=msg.encode("utf-8"), headers={"Title": title})
            urllib.request.urlopen(req, timeout=10)
        except Exception:
            pass


def prompt_for(item_id, q):
    """The fenced prompt block under '## <id> ' in the prompt doc, or None."""
    head = re.compile(r"^##\s+" + re.escape(item_id) + r"(?=\s)")
    lines, i = [], None
    for d in (q.get("docs") or [q.get("doc")]):
        try:
            with open(os.path.join(ROOT, d)) as f:
                lines = f.read().split("\n")
        except (OSError, TypeError):
            continue
        i = next((n for n, l in enumerate(lines) if head.match(l)), None)
        if i is not None:
            break
    if i is None:
        return None
    for n in range(i + 1, len(lines)):
        if lines[n].startswith("## "):
            return None
        m = re.match(r"^(`{3,})\w*\s*$", lines[n])
        if m:
            fence, body = m.group(1), []
            for l in lines[n + 1:]:
                if l.strip() == fence:
                    return "\n".join(body)
                body.append(l)
    return None


def figma_up():
    u = urlparse(FIGMA_URL)
    try:
        socket.create_connection((u.hostname, u.port or 80), timeout=3).close()
        return True
    except OSError:
        return False


def dirty(q):
    allow = list(q.get("allow_dirty", [])) + ["build/"]
    bad = []
    for line in git("status", "--porcelain", strip=False).split("\n"):
        if not line.strip():
            continue
        path = line[3:].strip().strip('"')
        if any(path == a or path.startswith(a) for a in allow):
            continue
        bad.append(line.strip())
    return bad


def parse_json(out):
    for line in reversed((out or "").strip().splitlines()):
        line = line.strip()
        if line.startswith("{"):
            try:
                return json.loads(line)
            except ValueError:
                continue
    return None


def wait_hint(text):
    m = re.search(r"limit reached\|(\d{9,11})", text, re.I)
    if m:
        return max(60, int(m.group(1)) - int(time.time())) + 30
    m = re.search(
        r"(?:reset|retry|try again)[^0-9\n]{0,30}(\d+(?:\.\d+)?)\s*"
        r"(seconds?|secs?|s|minutes?|mins?|m|hours?|hrs?|h)\b", text, re.I)
    if not m:
        return None
    unit = {"s": 1, "m": 60, "h": 3600}[m.group(2)[0].lower()]
    return int(float(m.group(1)) * unit) + 30


def call_agy(prompt, cid):
    cmd = [AGY]
    if cid:
        cmd += ["--conversation", cid]
    cmd += ["-p", prompt, "--output-format", "json", "--print-timeout", PRINT_TIMEOUT] + AGY_FLAGS
    try:
        r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=HARD_TIMEOUT)
        return r.returncode, r.stdout or "", r.stderr or ""
    except subprocess.TimeoutExpired:
        return 124, "", "hard timeout: the attempt ran past %d seconds" % HARD_TIMEOUT


def call_claude(prompt, cid):
    """Run one prompt through Claude Code and return (rc, out, err) in the shape the loop expects:
    the raw output first, then one adapted JSON line (status, conversation_id, usage.total_tokens)."""
    cmd = [CLAUDE_BIN]
    if cid:
        cmd += ["--resume", cid]
    cmd += ["-p", prompt, "--output-format", "json"] + CLAUDE_FLAGS
    try:
        r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=HARD_TIMEOUT)
    except subprocess.TimeoutExpired:
        return 124, "", "hard timeout: the attempt ran past %d seconds" % HARD_TIMEOUT
    raw = (r.stdout or "").strip()
    data = None
    for line in reversed(raw.splitlines()):
        try:
            data = json.loads(line)
            break
        except ValueError:
            continue
    out = raw
    if isinstance(data, dict):
        u = data.get("usage") or {}
        total = sum(int(u.get(k) or 0) for k in ("input_tokens", "output_tokens", "cache_creation_input_tokens"))
        ok = r.returncode == 0 and not data.get("is_error") and data.get("subtype", "success") == "success"
        adapted = {"status": "SUCCESS" if ok else "ERROR", "conversation_id": data.get("session_id"),
                   "usage": {"total_tokens": total}}
        out = raw + "\n" + json.dumps(adapted)
    return r.returncode, out, r.stderr or ""


def call_agent(prompt, cid):
    return call_claude(prompt, cid) if AGENT == "claude" else call_agy(prompt, cid)


def nap(seconds, st, item_id, reason):
    until = dt.datetime.now(IST) + dt.timedelta(seconds=seconds)
    st.set(item_id, status="paused", resumeAt=until.isoformat(timespec="seconds"),
           note="%s. Trying again at %s IST." % (
               reason, until.strftime("%H:%M" if seconds < 20 * 3600 else "%a %d %b %H:%M")))
    st.runner("paused", reason)
    print("[%s] %s; waiting %ds" % (now(), reason, seconds), flush=True)
    end = time.time() + seconds
    while time.time() < end:
        if os.path.exists(STOP):
            return False
        time.sleep(max(0, min(15, end - time.time())))
    return True


def hold_seconds():
    """Seconds left until HOLD_UNTIL (plus a small buffer), or 0 when unset, malformed or past."""
    if not HOLD_UNTIL_RAW:
        return 0
    try:
        t = dt.datetime.fromisoformat(HOLD_UNTIL_RAW)
    except ValueError:
        return 0
    if t.tzinfo is None:
        t = t.replace(tzinfo=IST)
    return max(0, int((t - dt.datetime.now(IST)).total_seconds()) + HOLD_BUFFER)


def read_report(item_id):
    try:
        with open(os.path.join(REPORTS, item_id + ".md")) as f:
            text = f.read()
    except OSError:
        return None
    hdr = {}
    for line in text.split("\n")[:12]:
        m = re.match(r"^(STATUS|COMMIT|TESTS|NOTES):\s*(.*)$", line.strip(), re.I)
        if m:
            hdr[m.group(1).lower()] = m.group(2).strip()
    return hdr


def finish(item, q, st, head0):
    """Check a finished prompt. Returns a stop reason, or None if all is well."""
    item_id = item["id"]
    hdr = read_report(item_id)
    problems = []
    if hdr is None:
        problems.append("no report at build/reports/%s.md" % item_id)
    elif hdr.get("status", "").lower() != "green":
        problems.append("its report says STATUS: %s" % (hdr.get("status") or "missing"))
    head1 = git("rev-parse", "HEAD")
    if item.get("commit", True) and head1 == head0:
        problems.append("no new commit")
    bad = dirty(q)
    if bad:
        problems.append("uncommitted changes left (%s)" % bad[0])
    if problems:
        note = "Needs a look: " + "; ".join(problems)
        st.set(item_id, status="needs-you", note=note)
        notify("Cove queue: needs you", "%s: %s" % (item_id, note))
        return "%s needs a look" % item_id
    tests = None
    m = re.search(r"\d[\d,]*", (hdr or {}).get("tests", ""))
    if m:
        tests = int(m.group(0).replace(",", ""))
    notes = (hdr or {}).get("notes", "")
    st.set(item_id, status="done", doneAt=now(), commit=git("rev-parse", "--short", "HEAD") if head1 != head0 else None,
           tests=tests, note="" if notes.lower() in ("", "none") else notes)
    notify("Cove queue: done", "%s finished (%s)" % (item_id, item.get("title", "")))
    if item.get("pause_after"):
        notify("Cove queue: paused for review", "Paused after %s as planned. Tell Claude go ahead, or run: python3 tool/run_queue.py go" % item_id)
        return wait_for_go(item_id, st)
    return None


def wait_for_go(item_id, st):
    """Stay alive at a planned pause until build/queue/GO appears (Claude or `run_queue.py go` writes it).
    Returns None to carry on, or a reason to stop. Gives up after PAUSE_WAIT_HOURS so the Mac can sleep."""
    if os.path.exists(GO):
        os.remove(GO)
    st.runner("waiting", "paused for review after %s; waiting for go ahead" % item_id)
    end = time.time() + PAUSE_WAIT_HOURS * 3600
    while time.time() < end:
        if os.path.exists(STOP):
            return "stopped by you"
        if os.path.exists(GO):
            os.remove(GO)
            notify("Cove queue: going on", "Go ahead received after %s." % item_id)
            st.runner("running", "after the review of %s" % item_id)
            return None
        time.sleep(10)
    return "paused for review after %s (no go ahead within %g h; run it again)" % (item_id, PAUSE_WAIT_HOURS)


def work(item, q, st):
    """Run one queue item. Returns None to carry on, or a reason to stop the queue."""
    item_id = item["id"]
    it = st.item(item_id)
    if it["status"] == "done":
        return None
    if item.get("gate") and not it.get("acked"):
        st.set(item_id, status="needs-you", note=item["gate"])
        notify("Cove queue: your turn", "Before %s: %s" % (item_id, item["gate"]))
        return "waiting for you before %s" % item_id
    bad = dirty(q)
    if bad and not it.get("startedAt"):  # a half-done prompt owns its own uncommitted changes
        st.set(item_id, status="needs-you", note="Uncommitted changes in the repo: " + bad[0])
        notify("Cove queue: needs you", "Uncommitted changes in the repo before %s" % item_id)
        return "uncommitted changes before %s" % item_id
    branch = git("rev-parse", "--abbrev-ref", "HEAD")
    if q.get("branch") and branch != q["branch"]:
        st.set(item_id, status="needs-you", note="Repo is on %s, expected %s." % (branch, q["branch"]))
        notify("Cove queue: needs you", "Wrong branch: %s" % branch)
        return "wrong branch"
    base = prompt_for(item_id, q) or ("Do prompt %s from %s." % (item_id, q.get("doc", "the prompt doc")))
    head0 = git("rev-parse", "HEAD")
    while True:
        it = st.item(item_id)
        if os.path.exists(STOP):
            return "stopped by you"
        left = hold_seconds()
        if left > 0:
            if not nap(left, st, item_id, "Holding for the Antigravity reset"):
                return "stopped by you"
            continue
        if it["attempts"] >= MAX_ATTEMPTS or it.get("waits", 0) > MAX_WAITS:
            st.set(item_id, status="needs-you", note="Gave up after repeated failures. See build/queue/logs/.")
            notify("Cove queue: needs you", "%s keeps failing" % item_id)
            return "%s keeps failing" % item_id
        if item.get("needs_figma", True) and not figma_up():
            st.set(item_id, status="needs-you",
                   note="Open the Figma desktop app with the file open and its MCP server on, then run the queue again.")
            notify("Cove queue: needs you", "Figma desktop app is not reachable. Open it, then run the queue again.")
            return "Figma not reachable"
        interrupted = bool(it.get("startedAt"))
        # a conversation id only works with the agent that made it
        cid = it.get("conversation_id") if interrupted and it.get("agent", "agy") == AGENT else None
        if interrupted:
            prompt = RESUME.format(id=item_id) + ("" if cid else "\n\n" + base)
        else:
            prompt = base
        prompt += SUFFIX.format(id=item_id)
        attempt = it["attempts"] + 1
        st.set(item_id, status="running", attempts=attempt, startedAt=it.get("startedAt") or now(), note="")
        st.runner("running", item_id)
        print("[%s] %s: attempt %d%s" % (now(), item_id, attempt, " (resuming)" if interrupted else ""), flush=True)
        rc, out, err = call_agent(prompt, cid)
        os.makedirs(LOGS, exist_ok=True)
        with open(os.path.join(LOGS, "%s.%d.log" % (item_id, attempt)), "w") as f:
            f.write("rc=%s\n--- stdout ---\n%s\n--- stderr ---\n%s\n" % (rc, out, err))
        data = parse_json(out)
        it = st.item(item_id)
        if data:
            used = (data.get("usage") or {}).get("total_tokens") or 0
            st.set(item_id, conversation_id=data.get("conversation_id") or it.get("conversation_id"),
                   agent=AGENT, tokens=(it.get("tokens") or 0) + used)
        denied = bool(data and data.get("denied_actions")) or "auto-denied" in err
        if denied and not os.path.exists(os.path.join(REPORTS, item_id + ".md")):
            note = ("Antigravity was refused a command in headless mode, so it could not finish. "
                    "Run again with: AGY_FLAGS=\"--dangerously-skip-permissions\" python3 tool/run_queue.py run "
                    "(it picks up %s where it stopped). --mode auto is not available on this account." % item_id)
            st.set(item_id, status="needs-you", note=note)
            notify("Cove queue: needs you", "%s: commands were denied. See the note in status." % item_id)
            return "%s was denied a command" % item_id
        if rc == 0 and data and str(data.get("status", "")).upper() == "SUCCESS":
            return finish(item, q, st, head0)
        text = out + "\n" + err
        if QUOTA.search(text):
            st.set(item_id, attempts=attempt - 1, waits=it.get("waits", 0) + 1)
            if not nap(min(wait_hint(text) or WAIT_QUOTA, 6 * 3600), st, item_id, "Antigravity quota reached"):
                return "stopped by you"
            continue
        if NET.search(text):
            st.set(item_id, attempts=attempt - 1, waits=it.get("waits", 0) + 1)
            if not nap(WAIT_NET, st, item_id, "Network problem"):
                return "stopped by you"
            continue
        snippet = " ".join(text.split())[:240]
        st.set(item_id, status="needs-you", note="agy stopped with an error I do not recognise: " + snippet)
        notify("Cove queue: needs you", "%s failed. See build/queue/logs/." % item_id)
        return "%s failed" % item_id


def cmd_run(_args):
    q = load(QFILE, None)
    if not q or not q.get("items"):
        sys.exit("No queue found at product/queue.json")
    binary = CLAUDE_BIN if AGENT == "claude" else AGY
    if not shutil.which(binary):
        sys.exit("Cannot find %s on the path. Run: %s --version" % (binary, binary))
    if AGENT == "claude" and "--mcp-config" in CLAUDE_FLAGS:
        cfg = CLAUDE_FLAGS[CLAUDE_FLAGS.index("--mcp-config") + 1]
        if not os.path.exists(os.path.join(ROOT, cfg)):
            sys.exit("Missing %s (the Figma MCP settings for Claude Code)." % cfg)
    if os.path.exists(STOP):
        os.remove(STOP)
    if sys.platform == "darwin" and shutil.which("caffeinate"):
        subprocess.Popen(["caffeinate", "-i", "-w", str(os.getpid())])
    st = State()
    for item in q["items"]:
        if os.path.exists(STOP):
            st.runner("stopped", "stopped by you")
            notify("Cove queue: stopped", "Stopped by you.")
            return 0
        reason = work(item, q, st)
        if reason:
            st.runner("stopped", reason)
            return 0
    st.runner("idle", "queue finished")
    notify("Cove queue: finished", "Every prompt in the queue is done.")
    return 0


def cmd_status(_args):
    q = load(QFILE, {"items": []})
    st = State()
    r = st.d.get("runner", {})
    print("Runner: %s %s (at %s)" % (r.get("status", "never run"), r.get("reason", ""), r.get("at", "")))
    total = 0
    for item in q.get("items", []):
        it = st.d["items"].get(item["id"], {})
        total += it.get("tokens") or 0
        print("%-12s %-10s tries=%s tokens=%s %s %s" % (
            item["id"], it.get("status", "queued"), it.get("attempts", 0), it.get("tokens", "-"),
            it.get("commit") or "", it.get("note") or ""))
    print("Tokens used by the queue so far: %d" % total)
    return 0


def cmd_dashboard(_args):
    st = State()
    render_dashboard(st.d)
    print("Wrote %s" % DASH)
    if sys.platform == "darwin":
        subprocess.run(["open", DASH])
    return 0


def cmd_go(_args):
    os.makedirs(QDIR, exist_ok=True)
    open(GO, "w").close()
    print("Go ahead noted. A runner waiting at a review pause will carry on within 10 seconds.")
    return 0


def cmd_ack(args):
    st = State()
    it = st.item(args.id)
    st.set(args.id, acked=True, status="queued" if it["status"] == "needs-you" else it["status"], note="")
    print("Noted. Run: python3 tool/run_queue.py run")
    return 0


def cmd_retry(args):
    st = State()
    acked = st.item(args.id).get("acked")
    st.d["items"][args.id] = {"status": "queued", "attempts": 0, "acked": acked}
    st.flush()
    print("%s is back in the queue." % args.id)
    return 0


def cmd_stop(_args):
    os.makedirs(QDIR, exist_ok=True)
    open(STOP, "w").close()
    print("The queue will stop after the current prompt.")
    return 0


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd")
    sub.required = True
    sub.add_parser("run").set_defaults(fn=cmd_run)
    sub.add_parser("status").set_defaults(fn=cmd_status)
    sub.add_parser("stop").set_defaults(fn=cmd_stop)
    sub.add_parser("dashboard").set_defaults(fn=cmd_dashboard)
    sub.add_parser("go").set_defaults(fn=cmd_go)
    for name, fn in (("ack", cmd_ack), ("retry", cmd_retry)):
        sp = sub.add_parser(name)
        sp.add_argument("id")
        sp.set_defaults(fn=fn)
    args = p.parse_args()
    sys.exit(args.fn(args))


if __name__ == "__main__":
    main()
