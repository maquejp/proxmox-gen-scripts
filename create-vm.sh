#!/usr/bin/env bash

set -euo pipefail

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/lib" && pwd)"
source "${LIB_DIR}/common.sh"
source "${LIB_DIR}/default.sh"

# Proxmox configuration
STORAGE="${PROXMOX_STORAGE}"
BRIDGE="${PROXMOX_BRIDGE}"
GATEWAY="${PROXMOX_GATEWAY}"
MACHINE="${PROXMOX_MACHINE}"
BIOS="${PROXMOX_BIOS}"
CPU="${PROXMOX_CPU}"
OS_TYPE="${PROXMOX_OS_TYPE}"

# Rocky Linux image
ROCKY_IMAGE="${ROCKY_IMAGE_DEFAULT}"

log_info "Creating Proxmox VM with the following configuration:"
log_info "  Storage: ${STORAGE}"
log_info "  Bridge: ${BRIDGE}"
log_info "  Gateway: ${GATEWAY}"
log_info "  Machine: ${MACHINE}"
log_info "  BIOS: ${BIOS}"
log_info "  CPU: ${CPU}"
log_info "  OS Type: ${OS_TYPE}"

log_info "  Cores: ${CORES}"
log_info "  Memory: ${MEMORY}"
log_info "  Disk: ${DISK}"

log_info "  Rocky Linux image: ${ROCKY_IMAGE}"
log_info "  Rocky Linux download URL: ${ROCKY_IMAGE_DOWNLOAD_URL}"