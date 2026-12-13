#!/usr/bin/env bash

# ==============================================================================
# Java runtime
# ==============================================================================

JAVA_MAJOR_VERSION="25"

install_java() {
  if run_remote javac -version >/dev/null 2>&1; then
    log_info "Java already installed: $(run_remote java -version 2>&1 | head -n 1)"
    return
  fi

  log_info "Installing Java ${JAVA_MAJOR_VERSION}..."
  run_remote bash -s -- "$JAVA_MAJOR_VERSION" <<'REMOTE'
set -euo pipefail
JAVA_MAJOR_VERSION="$1"

sudo dnf install -y \
  "java-${JAVA_MAJOR_VERSION}-openjdk-devel" \
  unzip
REMOTE

  log_success "Java installed: $(run_remote java -version 2>&1 | head -n 1)"
}

install_maven() {
  if run_remote command -v mvn >/dev/null 2>&1; then
    log_info "Maven already installed: $(run_remote mvn --version | head -n 1)"
  else
    log_info "Installing Maven..."
    run_remote sudo dnf install -y maven

    log_info "Selecting Java ${JAVA_MAJOR_VERSION} for Maven..."
    run_remote sudo alternatives --set java "/usr/lib/jvm/java-${JAVA_MAJOR_VERSION}-openjdk/bin/java" || true
    run_remote sudo alternatives --set javac "/usr/lib/jvm/java-${JAVA_MAJOR_VERSION}-openjdk/bin/javac" || true

    log_success "Maven installed: $(run_remote mvn --version | head -n 1)"
  fi
}
