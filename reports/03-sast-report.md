# SAST Report — Phase 3 (Bandit + Semgrep)

**Project:** CYC386 SSD Lab Final — Campus Event Monitoring System
**Authors:** Zohaib Ahmad Tariq (FA23-BCT-054), Muhammad Naeem (FA23-BCT-027)
**Date:** 2026-12-23
**Scope:** all Python under `src/` (both services: `src/binary-exploit/`
and `src/event-streaming/`), 797 lines scanned by Bandit.
**Tools:** Bandit 1.9.4, Semgrep 1.190.0 (both run in `.venv-p3`).
**Raw output:** `reports/03-sast-bandit.txt`,
`reports/03-sast-semgrep.json` (+ `reports/03-sast-semgrep-stderr.txt`).

## Summary

| Tool | Findings | High | Medium | Low |
| --- | --- | --- | --- | --- |
| Bandit 1.9.4 | 13 | 0 | 1 | 12 |
| Semgrep 1.190.0 (`--config auto`, 297 rules, 20 files) | 1 | 1 (ERROR severity, see S-01) | 0 | 0 |

**No High-severity Bandit finding. No finding required a code change:**
every finding below is either a documented lab design choice, a dummy
lab credential, or a false positive. Each one is dispositioned
individually — nothing was silently ignored.

## Bandit findings

### B-01 — B404/B603: `subprocess` use in `app.py` (2 findings, Low)
*Locations:* `src/binary-exploit/app.py:31` (import), `:80`
(`subprocess.run(cmd, ...)`).
*Disposition:* **By design — no fix.** Calling the native helper binary
is the entire purpose of this service (A3). The call uses an argv list
with `shell=False` (the default) and a 5-second timeout; user input is
passed as a single argv element, never through a shell. This is the
known, intended attack surface of the lab, and the hardened binary +
web checks are the mitigations (see `docs/A3-mitigations.md`).

### B-02 — B105: hardcoded JWT dummy secret in `auth.py` (1 finding, Low)
*Location:* `src/binary-exploit/auth.py:55` —
`_DUMMY_SECRET = "lab-only-dummy-secret-change-me-in-production"`.
*Disposition:* **Accepted, labelled dummy — no fix in the lab.**
The secret is read from the `JWT_SECRET` environment variable first;
the in-code value is only a fallback for local lab runs and is named
`_DUMMY_SECRET` with a comment stating it must never be used outside
the lab. In a deployed system the secret must come from a secret
manager and the fallback must be removed (fail closed if unset).
Recorded as a deployment requirement, not a code bug.

### B-03 — B105: dummy lab user passwords in `auth.py` (3 findings, Low)
*Location:* `src/binary-exploit/auth.py:63-65` — `admin-lab-only`,
`analyst-lab-only`, `viewer-lab-only`.
*Disposition:* **Accepted, dummy lab credentials — no fix in the lab.**
These exist so the demo and the pentest can run without a real
identity provider. The module docstring states this plainly and that
a deployed system must use a real user store (LDAP/IdP). No real
credential is present anywhere in the repo.

### B-04 — B105: `token_type: "Bearer"` flagged as a password (1 finding, Low)
*Location:* `src/binary-exploit/auth.py:178`.
*Disposition:* **False positive.** `"Bearer"` is the OAuth 2.0 token
type label in the login response, not a credential.

### B-05 — B108: hardcoded `/tmp` path in `exploit.py` (1 finding, Medium)
*Location:* `src/binary-exploit/exploit.py:60` —
`FLAG_FILE = "/tmp/pwned.txt"`.
*Disposition:* **Pre-existing A3 code — no fix.** This is the
Assignment 3 exploit script's flag file (the success marker `win()`
writes). It is lab-only, world-writable `/tmp` is the point of the
demo, and the file contains no sensitive data. Left unchanged so the
A3 evidence stays reproducible.

### B-06 — B105: test passwords in `test_auth.py` (5 findings, Low)
*Locations:* `src/binary-exploit/test_auth.py:60, 79, 84, 98, 100` —
the dummy lab passwords and the deliberately-wrong passwords
(`"wrong"`, `"x"`) used to prove 401 responses.
*Disposition:* **False positives / test fixtures.** Test code asserting
that wrong passwords are rejected must contain wrong passwords.

## Semgrep findings

### S-01 — `python.jwt.security.jwt-hardcode.jwt-python-hardcoded-secret` (ERROR)
*Location:* `src/binary-exploit/test_auth.py:51` —
`pyjwt.encode(..., "a-different-secret", algorithm="HS256")`.
*Disposition:* **False positive / test fixture.** The test deliberately
signs a token with a *different* secret to prove `decode_token()`
rejects it (negative test). It is not a secret used by the service.
No fix.

*Note:* Semgrep did **not** flag the dummy secret in `auth.py`
because it is never passed directly to a JWT call — it is assigned
via the environment-variable fallback (`JWT_SECRET =
os.environ.get("JWT_SECRET", _DUMMY_SECRET)`). Bandit B-02 above
covers that value.

## What SAST did not cover
* The C sources (`vuln.c`, `vuln_fixed.c`) — Bandit/Semgrep scan Python
  only. The C hardening was verified in A3 with `checksec`-style
  checks (`build_vuln.sh` / `build_hardened.sh` output) and is
  re-verified by the pentest's T80 exploit check.
* The Kafka/Pulsar/Redis configs under `docker/configs/tls/` — design-
  only text configs, no brokers to scan against here.

## Reproduce
```bash
cd ~/workspace/ssd-lab-final
.venv-p3/bin/bandit -r src/ -f txt -o reports/03-sast-bandit.txt
.venv-p3/bin/semgrep --config auto --json -o reports/03-sast-semgrep.json src/
```
