#!/usr/bin/env bash

# ==============================================================================
# Default configuration for Proxmox development VM scripts
# ==============================================================================

# VM lifecycle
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

# Defaults
CORES=6
MEMORY="16G"
DISK="20G"

# Rocky Linux image
ROCKY_IMAGE_DEFAULT="/var/lib/vz/template/qcow2/Rocky-10-GenericCloud-Base.latest.x86_64.qcow2"
ROCKY_IMAGE_DOWNLOAD_URL="https://dl.rockylinux.org/pub/rocky/10/images/x86_64/Rocky-10-GenericCloud-Base.latest.x86_64.qcow2"