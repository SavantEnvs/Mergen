# syntax=docker/dockerfile:1.7
# Commit image for Mergen (x86-64 PE -> LLVM IR lifter), built on the org base.
FROM ghcr.io/savantenvs/base:20261023

ARG COMMIT
ARG REPO_URL
ARG SOURCE_DATE_EPOCH
ARG SANITIZER_FLAGS
ARG COVERAGE_FLAGS=
ARG MAYHEM_JOBS=

# Mergen needs LLVM 18 exactly (upstream's Dockerfile uses llvm.sh 18); Debian trixie packages it.
USER root
RUN [ -n "$SOURCE_DATE_EPOCH" ] && repro-sources-list.sh || true ; \
    apt-get update && apt-get install -yq --no-install-recommends \
        llvm-18-dev libzstd-dev zlib1g-dev libxml2-dev libedit-dev libffi-dev libcurl4-openssl-dev \
    && rm -rf /var/lib/apt/lists/*

# The upstream CMake build FetchContent-clones three dependencies at configure time. Pre-fetch them
# at the exact revisions upstream pins (CMakeLists.txt) so build.sh configures offline
# (FETCHCONTENT_SOURCE_DIR_* + FETCHCONTENT_FULLY_DISCONNECTED). Header-only (linux-pe, magic_enum)
# or built by the project's own CMake from src/ (Zydis + its Zycore submodule).
RUN set -eux; \
    fetch() { d="/opt/toolchains/deps/$1/src"; mkdir -p "$d"; \
      git clone -q "$2" "$d"; git -C "$d" checkout -q "$3"; \
      test "$(git -C "$d" rev-parse HEAD)" = "$3"; \
      git -C "$d" submodule update -q --init --recursive; }; \
    fetch linux-pe-be6d1f6 https://github.com/can1357/linux-pe be6d1f6fc30fb8058b5220e0bb2652a6dc8ec0b0; \
    fetch magic_enum-a413fcc https://github.com/Neargye/magic_enum a413fcc9c46a020a746907136a384c227f3cd095; \
    fetch zydis-4.1.0 https://github.com/zyantific/zydis 569320ad3c4856da13b9dbf1f0d9e20bda63870e; \
    chmod -R a+rX,go-w /opt/toolchains/deps

USER mayhem
WORKDIR /mayhem
COPY --chown=2000:2000 . /mayhem

RUN if [ -x /opt/mayhem/ccache/prefill ]; then /opt/mayhem/ccache/prefill bash mayhem/build.sh; \
    else bash mayhem/build.sh; fi

RUN if [ -f mayhem/test.sh ]; then bash mayhem/test.sh; else echo "no mayhem/test.sh"; fi

LABEL org.opencontainers.image.source="${REPO_URL}" \
      org.opencontainers.image.revision="${COMMIT}" \
      rlenv.tier="commit" \
      rlenv.source_date_epoch="${SOURCE_DATE_EPOCH}" \
      rlenv.user="mayhem"

USER mayhem
WORKDIR /mayhem
