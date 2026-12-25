# Integration with the Final Lab Project — CYC386 Assignment 3

## The Final Lab Project

The CYC386 Final Lab Project is an end-to-end secure cloud-native DevSecOps
platform: containerised microservices on Docker and Kubernetes, event
streaming with Kafka or Pulsar, Redis caching, Terraform and Vault for
infrastructure, and Prometheus, Falco and IBM QRadar for monitoring
(demo date December 26, 2026). Web-based binary exploitation is one of its
named topics, in Phase 3 (Secure Implementation and Testing) and in the
Secure Coding domain.

## Where web-reachable binaries appear in that architecture

This assignment used one tiny example — a Flask wrapper calling a C helper —
but the same shape appears all over the Final Lab platform:

- An **image-processing or file-conversion microservice** calls a native
  library (libpng, FFmpeg, ImageMagick) with user-supplied files.
- An **API gateway or upload service** hands files to a parser written in C.
- A **legacy helper binary** is wrapped in a container and called over HTTP
  by other services.
- A **Python or Node service** loads a native library through ctypes, N-API
  or JNI.

Every one of those is the same pattern as this assignment: a web request
reaches a memory-unsafe component. So the same two bugs (stack overflow and
format string) are reachable from the network, and the same defences apply.

## Two concrete controls for the Final Lab Project

### Control 1 — CI security gate (SAST)

Add a CodeQL or Semgrep rule to the CI pipeline that **fails the build**
when a banned API appears: `strcpy`, `strcat`, `sprintf`, `gets`, and
`printf` with a non-constant format string. The rule runs on every pull
request, so the vulnerable pattern in this assignment could never reach a
container image. The gate belongs in the Phase 6 DevSecOps pipeline, next to
the SonarQube and Trivy scans. Example Semgrep rule idea (to be written
against the project codebase):

```yaml
# sketch: fail on strcpy / printf(user_input)
rules:
  - id: no-unsafe-strcpy
    pattern: strcpy($DST, $SRC)
    message: "Use strncpy with an explicit length check instead of strcpy."
    severity: ERROR
  - id: no-format-string
    pattern: printf($X, ...)
    # only flags when $X is not a string literal
    message: "Never pass user input as a printf format string."
    severity: ERROR
```

### Control 2 — Falco runtime rule

Add a Falco rule that alerts when a helper binary is started with an
unusually long argument, or when a web-facing container spawns an
unexpected child process. For example: alert on any exec of the greeting
helper with an argument longer than 64 characters, and on any process that
writes to `/tmp/pwned.txt`-style paths from a web-facing container. The
alert goes to QRadar, where the Phase 6 monitoring already collects Falco
events. This catches the attack at run time even if a vulnerable binary
slips past the CI gate.

## Threat model / SRD addition (draft)

Under "Web-reachable native components" in the project threat model, add:

> Any service that passes HTTP input to a native binary or library is in
> scope for memory-corruption testing. Threats: stack buffer overflow
> (CWE-121) leading to remote code execution, and format-string disclosure
> (CWE-134) leaking addresses. Controls: length-checked APIs and explicit
> bounds validation in code; full compiler hardening
> (-fstack-protector-strong, -D_FORTIFY_SOURCE=2, -fPIE -pie,
> -Wl,-z,relro,-z,now); web-layer allow-lists and size limits; non-root
> containers with read-only filesystems and dropped capabilities; SAST gate
> in CI; Falco runtime detection. Residual risk: medium — a memory bug in a
> third-party native library would need the same controls plus dependency
> scanning.
