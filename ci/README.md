# ci/ — CI/CD pipeline (Phase 6, brief §5 item 10, §6 Phase 6)

Team: Zohaib Ahmad Tariq (FA23-BCT-054) + Muhammad Naeem (FA23-BCT-027).

## Status — NOT RUN YET

No pipeline run has happened. There is no Docker, no live service and no
GitHub runner in this environment, so **no workflow in this directory has
ever executed here**. The first green run happens on GitHub after push.
Nothing in this directory claims a run, a scan result, or a deployment.

## Layout

| File | What it is |
|---|---|
| `ci.yml` | Build + test + all SAST/image/secret gates |
| `dast.yml` | OWASP ZAP baseline + targeted API scan |
| `deploy.yml` | Build + push to GHCR + Helm upgrade, gated on CI |
| `semgrep-rules.yml` | Real Semgrep rules for the banned C APIs |
| `bandit.yaml` | Bandit config used by the SAST gate |
| `README.md` | This file |

`.github/workflows/` holds **identical copies** of `ci.yml`, `dast.yml`
and `deploy.yml` — that directory is what GitHub actually runs; `ci/`
is the brief §8 location. Keep the two in sync (verified with
`diff -r ci .github/workflows`).

## Gates — every gate FAILS THE BUILD

There are no advisory-only gates. Each gate, what it blocks, and how it
fails:

| Gate (job) | Tool | Blocks | Fails how |
|---|---|---|---|
| `build-test` | pytest + Flask smoke test | Broken build, failing tests, app not answering on `GET /greet` | Non-zero exit from pytest / curl |
| `bandit-sast` | Bandit | Python HIGH-severity issues (e.g. `subprocess` misuse, weak crypto) in `src/` | `bandit --severity-level high` exits 1 on any HIGH finding |
| `semgrep-sast` | Semgrep, rules in `semgrep-rules.yml` | Banned C APIs: `strcpy`, `strcat`, `sprintf`, `gets`, `printf` with a non-literal format string, `system()`/`popen()` with a non-literal command | Semgrep `--error`: exit 1 on any ERROR match |
| `codeql` | CodeQL (`security-extended` queries, python + c-cpp) | Security findings in Python and C code | Findings become code-scanning alerts; branch protection blocks the PR |
| `sonarqube` | SonarQube scan + Quality Gate | Code smells, bugs, vulnerabilities, coverage below the gate | Quality Gate RED fails the `sonarqube-quality-gate-action` step |
| `gitleaks` | Gitleaks | Any committed secret (password, token, private key) | Gitleaks exits 1 on any finding |
| `trivy` | Trivy image scan | CRITICAL or HIGH vulnerabilities (fixable) in the built image | `--exit-code 1 --severity CRITICAL,HIGH` |
| `zap-baseline` (dast.yml) | OWASP ZAP baseline | High-risk web findings against the running app | `zap-baseline.py` exits 1 on FAIL + explicit JSON check for `riskcode 3` (High) |
| `zap-api-endpoints` (dast.yml) | OWASP ZAP baseline, targeted at `/greet?name=...` | High-risk findings on the A3 attack surface (user input → native helper binary) | Same as above |
| `deploy` (deploy.yml) | `workflow_run` gate + Trivy re-scan + Helm + `kubectl rollout status` | Deploying untested/unscanned code; deploying a vulnerable image; a failed rollout | Job runs only when CI concluded `success`; Trivy re-scan exits 1 on CRITICAL/HIGH; rollout status fails if pods are not Ready |

## DAST — the exact laptop command

Run ZAP locally against the Flask app (Docker on the laptop):

```bash
# 1. Start the hardened app (localhost only)
docker run --rm --read-only --cap-drop=ALL --tmpfs /tmp \
  -p 127.0.0.1:5000:5000 cyc386-greet-hardened

# 2. Baseline scan (from another terminal)
docker run --rm --network host \
  -v "$PWD/zap-output:/zap/wrk:rw" \
  ghcr.io/zaproxy/zaproxy:stable \
  zap-baseline.py -t http://127.0.0.1:5000 \
    -r zap-baseline-report.html -J zap-baseline-report.json -I
```

The GitHub job in `dast.yml` does the same thing: it builds the image,
starts the app on `127.0.0.1:5000`, waits for `GET /` to answer, then
runs `zap-baseline.py`. Endpoints scanned: `GET /` and
`GET /greet?name=<value>` (the A3 attack surface).

## Deploy gate

`deploy.yml` triggers only on `workflow_run` after the **CI** workflow
completes, and the job runs only when `conclusion == 'success'`. It then
builds and pushes to GHCR (`ghcr.io/<owner>/cyc386-greet-hardened`,
placeholder registry for the lab), re-scans the pushed image with Trivy,
and runs `helm upgrade --install` against the lab Minikube cluster
(kubeconfig from the `KUBECONFIG_B64` repository secret). No cluster
exists in this environment, so the Helm step has never run.

## Before the first run (GitHub)

1. Push the repo to GitHub (workflows run from `.github/workflows/`).
2. Set repository secrets: `SONAR_HOST_URL`, `SONAR_TOKEN`,
   `KUBECONFIG_B64` (base64 kubeconfig of the lab Minikube cluster).
3. Enable branch protection on `main` requiring the CI checks and
   code-scanning alerts, so a failing gate blocks the merge.
4. The first run is expected to need tuning (e.g. ZAP false positives
   on the lab app, Trivy findings in the base image) — tune the
   configuration, never silence a gate by deleting it.

## What is NOT here

- Jenkins: the brief allows Jenkins, and the team used it for the CSC418
  Lab Project, but this project uses GitHub Actions (simpler for a
  two-person lab repo; no EC2 runner to keep alive).
- AI/ML anomaly detection (brief §5 item 12, SR-15): not part of this
  pipeline; no model, dataset or evaluation exists yet.
