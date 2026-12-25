# Mitigations — CYC386 Assignment 3

## What was wrong

The lab binary `vuln.c` had two bugs:

1. **Stack buffer overflow (CWE-121).** `greet()` copied the `name` argument with
   `strcpy()` into a 64-byte stack buffer, with no length check. A name longer
   than 63 characters overwrote the saved frame pointer and the saved return
   address (offset 72, found with GDB and a cyclic pattern).
2. **Format string (CWE-134).** `echo_msg()` passed user input straight to
   `printf()` as the format string, so `%x` / `%p` leak stack data and `%n`
   can write to memory.

## Hardening steps applied

| # | Step | Where | Verified by |
|---|------|-------|-------------|
| 1 | Rebuilt with full hardening flags: `-O2 -fstack-protector-strong -D_FORTIFY_SOURCE=2 -fPIE -pie -Wl,-z,relro,-z,now` | `src/build_hardened.sh` | `evidence/checksec-hardened.txt`: Full RELRO, canary found, NX enabled, PIE enabled, FORTIFY enabled, BIND_NOW full |
| 2 | `strcpy()` replaced with `strncpy()` plus an explicit length check (max 63 characters); over-long input is rejected with an error message | `src/vuln_fixed.c`, `greet()` | Source review; binary prints "Error: name too long" instead of overflowing |
| 3 | `printf(msg)` replaced with `printf("%s\n", msg)` — input is data, never a format string | `src/vuln_fixed.c`, `echo_msg()` | Runtime check: the hardened binary prints `%x %x` literally (see `evidence/nonroot-run.txt`) |
| 4 | `win()` backdoor function removed entirely | `src/vuln_fixed.c` | Source review; no `win` symbol in the hardened binary |
| 5 | Web-layer control: name length limit (32 characters) and character allow-list `[A-Za-z0-9 _.-]`; violations get HTTP 400 | `src/app.py`, `WEB_CHECKS=1` | Source review (see re-test below) |
| 6 | Non-root runtime user: the Dockerfile runs as `appuser` (uid 10001), read-only root filesystem, all capabilities dropped (`--cap-drop=ALL`) | `src/Dockerfile` | Dockerfile review; the container was **not** executed (Docker was not available on the lab machine). The non-root part was demonstrated locally by running both binaries as user `nobody` (uid 65534) — see `evidence/nonroot-run.txt` |

## Which control stops the exploit

The exploit is stopped in layers, in this order:

1. **The web-layer check stops it first.** The 75-byte payload is longer than
   32 characters and contains characters outside the allow-list, so the Flask
   wrapper rejects the request with HTTP 400 and the binary is never started.
2. **The binary's own length check stops it next.** With the web check turned
   off, `greet()` rejects any name over 63 characters before copying it.
3. **The stack canary stops it if the input ever reaches the stack.** An
   overflow would corrupt the canary, and the process aborts instead of
   returning to attacker-controlled bytes.
4. **PIE + ASLR make the target unpredictable.** `win()` no longer sits at a
   fixed address, so the payload cannot aim at it — and `win()` does not
   exist in the hardened binary at all.

## Re-test (run on the authors' own laptop, WSL Ubuntu)

The live re-test was run on the authors' own laptop, in the same isolated lab:

```bash
# Hardened wrapper (hardened binary + web checks on), from src/:
VULN_BIN=./vuln_fixed WEB_CHECKS=1 python3 app.py
# In a second terminal, from the assignment folder:
python3 exploits/exploit.py
# Result: HTTP 400 "Input too long (max 32 characters)."
# and "[-] exploit did not succeed".
# Saved as evidence/exploit-hardened-fail.txt.
```

The corrected HTTP run against the vulnerable binary was also run there
(the same commands with `VULN_BIN=./vuln DISABLE_ASLR=1`): HTTP 200,
"ACCESS GRANTED: flag{stack_overflow_via_http}", saved as
evidence/exploit-http-success.txt. Both runs are recorded in the report
(Sections 4.4 and 5.4) with their outputs.

With `WEB_CHECKS` unset, the same run should print the binary's own
"Error: name too long" message instead (or the canary aborts the process if
the input ever reaches the stack).
