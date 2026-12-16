#!/usr/bin/env bash
# Daily run of the Bombay Times test suite on a Linux server (cron).
# Pulls the latest code, runs the suite headless and emails the report.
# Linux counterpart of run_daily.ps1 (Windows Task Scheduler).
#
# Usage:
#   scheduler/run_daily.sh                     # full suite + email
#   scheduler/run_daily.sh --no-email          # full suite, no email (for trying it out)
#   scheduler/run_daily.sh --no-email tests/test_bombaytimes_flow.py::test_search_flow
#
# Email settings: put them in scheduler/bt.env (not committed to git), e.g.
#   EMAIL_SMTP_HOST=smtp.office365.com
#   EMAIL_SMTP_PORT=587
#   EMAIL_FROM=bt-automation@company.com
#   EMAIL_USER=bt-automation@company.com
#   EMAIL_PASSWORD=...
# On Linux the report is always sent by SMTP (Outlook exists only on Windows).
#
# Cron entry, daily at 11:30 India time (crontab -e):
#   CRON_TZ=Asia/Kolkata
#   30 11 * * * /opt/Bombay_Times/scheduler/run_daily.sh
#
# Logs: reports/daily_logs/ (30 days). Report history: reports/history/ (30 days).

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2

SEND_EMAIL=1
if [ "${1:-}" = "--no-email" ]; then
    SEND_EMAIL=0
    shift
fi
TESTS="${1:-}"

LOG_DIR="$ROOT/reports/daily_logs"
mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/run_$(date +%Y-%m-%d_%H%M).log"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S')  $*" | tee -a "$LOG"; }

log "=== Bombay Times daily test run started ==="
log "Project folder: $ROOT"

# Pull the latest suite; keep going with the local code if that fails
if pull_out="$(git pull --ff-only origin master 2>&1)"; then
    log "git pull: $pull_out"
else
    log "git pull: $pull_out"
    log "WARNING: git pull failed - running the code already on this server"
fi

# Email settings (cron starts with an almost empty environment)
if [ -f "$ROOT/scheduler/bt.env" ]; then
    set -a; . "$ROOT/scheduler/bt.env"; set +a
fi
if [ "$SEND_EMAIL" = 1 ] && [ -z "${EMAIL_SMTP_HOST:-}" ]; then
    log "WARNING: EMAIL_SMTP_HOST is not set (scheduler/bt.env) - the email will not reach anyone"
fi

# Python: project virtualenv if there is one, otherwise python3
if [ -x "$ROOT/.venv/bin/python" ]; then
    PY="$ROOT/.venv/bin/python"
else
    PY="$(command -v python3 || command -v python)"
fi

export PYTHONIOENCODING=utf-8 PYTHONUTF8=1

ARGS=(-m pytest --headless --tb=short)
[ "$SEND_EMAIL" = 1 ] && ARGS+=(--send-email)
[ -n "$TESTS" ] && ARGS+=("$TESTS")
log "Running: $PY ${ARGS[*]}"

"$PY" "${ARGS[@]}" >> "$LOG" 2>&1
EXIT_CODE=$?

SUMMARY="$(grep -E '=+ .*(passed|failed|error).* =+' "$LOG" | tail -1 | sed -E 's/^=+ //; s/ =+$//')"
[ -n "$SUMMARY" ] && log "Result: $SUMMARY"
log "=== Finished with exit code $EXIT_CODE (0 = all passed, 1 = some tests failed) ==="

# Keep 30 days of logs and report history
find "$LOG_DIR" -name 'run_*.log' -mtime +30 -delete 2>/dev/null
find "$ROOT/reports/history" -mindepth 1 -maxdepth 1 -type d -mtime +30 -exec rm -rf {} + 2>/dev/null

exit $EXIT_CODE
