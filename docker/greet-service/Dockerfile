# Dockerfile - hardened deployment (CYC386 Assignment 3, Task 4)
#
# Multi-stage build: compile the HARDENED binary in a build image, then
# copy only the binary + web app into a slim runtime image. The runtime
# image runs as a non-root user, with a read-only root filesystem and all
# capabilities dropped (see the docker run command below).
#
# Build:
#   docker build -t cyc386-greet-hardened .
#
# Run (read-only root filesystem, no capabilities, non-root user,
# localhost-only port mapping):
#   docker run --rm --read-only --cap-drop=ALL --tmpfs /tmp \
#       -p 127.0.0.1:5000:5000 cyc386-greet-hardened
#
# The /tmp tmpfs is needed because Flask/Python need a writable temp
# directory; the application itself writes nothing to disk.
# NOTE: this container was not executed in the report lab (Docker was
# not available on the lab machine). The non-root part was demonstrated
# locally instead, by running both binaries as the unprivileged user
# "nobody" with a normal name (see evidence/nonroot-run.txt and the
# report, Task 4). The Flask wrapper was not run as a non-root user.

# ---------- build stage ----------
FROM ubuntu:24.04 AS build
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential python3 python3-pip \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY src/binary-exploit/vuln_fixed.c src/binary-exploit/app.py src/binary-exploit/auth.py src/binary-exploit/requirements.txt ./
RUN gcc -O2 -fstack-protector-strong -D_FORTIFY_SOURCE=2 -fPIE -pie \
        -Wl,-z,relro,-z,now -o vuln_fixed vuln_fixed.c \
 && pip install --no-cache-dir --break-system-packages -r requirements.txt

# ---------- runtime stage ----------
FROM ubuntu:24.04
RUN useradd -m -u 10001 appuser \
 && apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        python3 python3-flask python3-jwt \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/vuln_fixed /app/app.py /app/auth.py ./
RUN chmod a+rX /app/app.py /app/auth.py /app/vuln_fixed
USER appuser
ENV VULN_BIN=/app/vuln_fixed \
    WEB_CHECKS=1
EXPOSE 5000
CMD ["python3", "app.py"]
