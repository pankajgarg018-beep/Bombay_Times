# BombayTimes – Playwright Automation Suite

End-to-end validation framework for [bombaytimes.com](https://www.bombaytimes.com) built with **Python + Playwright + pytest**.

---

## What It Tests

| Area | Validations |
|---|---|
| Category navigation | Entertainment, Lifestyle, Dining, Travel, People, Specials, Astro, BT Picks |
| Article detail pages | Bollywood, Photo Story, BT Picks, Intimate Diaries, Festival, Astro Trends |
| Infinite scroll | Scroll an article slowly; the next 4 articles load, become visible and update the URL |
| Canonical URLs | Every navigated page – matches opened URL |
| Google Analytics | GA / GTM network calls fire on every page |
| AMP pages | Home Page, Bollywood, Photo Story, BT Picks, Intimate Diaries, Festival, Astro Trends |
| Author pages | Author link clickability, redirect, canonical + GA |
| Sitemap & RSS | 8 sitemap URLs + 1 RSS feed – HTTP 200 + valid XML |
| Search flow | Search bar opens, keyword submitted, results page reached |

**29 automated test cases** run sequentially and produce a full HTML + PDF report.

---

## Project Structure

```
BT_New/
├── conftest.py              # Pytest fixtures, browser setup, HTML/PDF report generation, email sender
├── pytest.ini               # Pytest settings (logging, test path, markers)
├── requirements.txt         # Pinned Python dependencies
├── send_report.py           # Standalone script: generate PDF + email the report manually
│
├── pages/
│   ├── base_page.py         # BasePage: shared navigation helpers (goto, click, click_role …)
│   └── home_page.py         # HomePage: all category/menu click methods
│
├── tests/
│   └── test_bombaytimes_flow.py  # All 29 test cases
│
├── scheduler/
│   ├── run_daily.ps1        # Daily run on Windows (Task Scheduler)
│   ├── register_task.ps1    # Registers the Windows scheduled task (11:30 daily)
│   └── run_daily.sh         # Daily run on a Linux server (cron)
│
└── reports/
    ├── bt_report.html        # Generated after each run
    ├── bt_report.pdf         # PDF version (attached to the email)
    └── test.log              # Full debug log
```

---

## Setup

```bash
# 1. Create and activate a virtual environment
python -m venv .venv
.venv\Scripts\activate        # Windows
# source .venv/bin/activate   # macOS / Linux

# 2. Install dependencies
pip install -r requirements.txt

# 3. Install Playwright browser (uses system Chrome if available)
playwright install chromium
# On a Linux server, also install the browser's system libraries:
# playwright install --with-deps chromium
```

---

## Running Tests

```bash
# Run the full suite (29 tests, ~4-5 min)
python -m pytest

# Full run that also emails the report
python -m pytest --send-email

# Run without a visible browser window (scheduled / CI runs)
python -m pytest --headless

# Run with minimal output
python -m pytest --tb=no -q

# Run a single test
python -m pytest tests/test_bombaytimes_flow.py::test_bollywood_article_detail_flow

# Run two tests together (e.g. detail + AMP)
python -m pytest tests/test_bombaytimes_flow.py::test_bollywood_article_detail_flow tests/test_bombaytimes_flow.py::test_amp_page_validation
```

The HTML report is saved to `reports/bt_report.html` after every run, and a
timestamped copy is kept in `reports/history/<date_time>/`.

- **Email is opt-in**: pass `--send-email` (or set `SEND_EMAIL=1`). Single-test
  debug runs no longer send mail.
- **Headless**: pass `--headless` (or set `HEADLESS=1`).
- **Retries**: each failing test is retried once after 5 s (`--reruns 1` in
  `pytest.ini`) to absorb network blips; pass `--reruns 0` to disable.
- **Canonical / GA checks fail the test**: if any page in a test has a
  canonical-URL mismatch or no GA calls, the test is marked FAILED with the
  details.
- **Fallback warnings**: if a menu link can't be clicked and the test opens the
  URL directly instead, the report shows a ⚠ warning on that test.

---

## Sending the Report by Email

Settings are in `_EMAIL_CONFIG` in `conftest.py`; `send_report.py` uses the same settings.

- **Windows (default):** sent through classic desktop Outlook from the
  account in `EMAIL_OUTLOOK_ACCOUNT` (classic Outlook must be set up and signed in).
- **SMTP (default on Linux, or `EMAIL_METHOD=smtp`):** set these environment
  variables, never hard-code the password:
  `EMAIL_SMTP_HOST`, `EMAIL_SMTP_PORT` (587), `EMAIL_FROM`, `EMAIL_USER`, `EMAIL_PASSWORD`.

```bash
# Re-send the latest report without running the tests
python send_report.py
```

---

## Running in Docker / AWS

See [aws/README.md](aws/README.md): Dockerfile, AWS Secrets Manager for the
email settings, ECS Fargate task and a daily EventBridge schedule.

---

## Running on a Linux Server

```bash
git clone https://github.com/pankajgarg018-beep/Bombay_Times.git /opt/Bombay_Times
cd /opt/Bombay_Times
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/playwright install --with-deps chromium

# Email settings (not committed to git)
cat > scheduler/bt.env <<'ENV'
EMAIL_SMTP_HOST=smtp.office365.com
EMAIL_SMTP_PORT=587
EMAIL_FROM=sender@company.com
EMAIL_USER=sender@company.com
EMAIL_PASSWORD=...
ENV
chmod 600 scheduler/bt.env

# Trial run without email, then with email
scheduler/run_daily.sh --no-email
scheduler/run_daily.sh

# Schedule daily at 11:30 India time (crontab -e)
CRON_TZ=Asia/Kolkata
30 11 * * * /opt/Bombay_Times/scheduler/run_daily.sh
```

Logs go to `reports/daily_logs/` and report copies to `reports/history/`;
both are kept for 30 days.

---

## Notes

- Tests run in **headed** Chrome (browser is visible) by default — use `--headless` for CI.
- Selectors prefer ARIA roles with href fallbacks; update them if the site markup changes.
- Test order is fixed (file order); `@pytest.mark.order(1)` pins the first test.
- Screenshots of failures are embedded in the HTML report.
