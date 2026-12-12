#!/usr/bin/env bash

# ==============================================================================
# Shared configuration for Proxmox development VM scripts
# ==============================================================================

# VM / access
DEV_USER="dev"
DEFAULT_PROTECTED_VMIDS=(100)

# Proxmox defaults
PROXMOX_STORAGE="local-lvm"
PROXMOX_BRIDGE="vmbr0"
PROXMOX_GATEWAY="192.168.88.1"
PROXMOX_MACHINE="q35"
PROXMOX_BIOS="seabios"
PROXMOX_CPU="host"
PROXMOX_OS_TYPE="l26"

# Resource defaults
DEFAULT_CORES=6
DEFAULT_MEMORY="16G"
DEFAULT_DISK="20G"

# SSH (admin key used for provisioning; no interactive SSH prompt)
SSH_PRIVATE_KEY_ADMIN="/root/.ssh/id_ed25519_vm_admin"
SSH_PUBLIC_KEY_ADMIN="/root/.ssh/id_ed25519_vm_admin.pub"
SSH_TIMEOUT=180
SSH_CONNECT_TIMEOUT=5

# Rocky Linux image
ROCKY_IMAGE_DEFAULT="/var/lib/vz/template/qcow2/Rocky-10-GenericCloud-Base.latest.x86_64.qcow2"
ROCKY_IMAGE_DOWNLOAD_URL="https://dl.rockylinux.org/pub/rocky/10/images/x86_64/Rocky-10-GenericCloud-Base.latest.x86_64.qcow2"

# Shell setup
EZA_VERSION="0.23.5"

# Git defaults (project initialization)
GIT_USER_NAME="dev"
GIT_USER_EMAIL="dev@localhost"
