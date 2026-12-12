#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/lib"
TEMPLATES_DIR="${SCRIPT_DIR}/templates"

source "${LIB_DIR}/config.sh"
source "${LIB_DIR}/common.sh"
source "${LIB_DIR}/proxmox.sh"
source "${LIB_DIR}/ssh.sh"
source "${LIB_DIR}/shell.sh"

# Defaults (interactive, no args)
NAME="dev"
VMID=""
IP=""
CORES="${DEFAULT_CORES}"
MEMORY="${DEFAULT_MEMORY}"
DISK="${DEFAULT_DISK}"
ROCKY_IMAGE="${ROCKY_IMAGE_DEFAULT}"

echo "=== Create development VM (Rocky Linux) ==="
echo

prompt_text NAME "VM name" "$NAME"
prompt_text VMID "VM ID"

DEFAULT_IP=""
if [[ "$VMID" =~ ^[0-9]+$ ]]; then
  DEFAULT_IP="192.168.88.${VMID}"
fi
prompt_text IP "Static IP" "$DEFAULT_IP"

prompt_text CORES "CPU cores" "$CORES"
prompt_text MEMORY "Memory" "$MEMORY"
prompt_text DISK "Disk size" "$DISK"

echo
log_info "Configuration summary:"
echo "  Name    : $NAME"
echo "  VM ID   : $VMID"
echo "  IP      : $IP"
echo "  Cores   : $CORES"
echo "  Memory  : $MEMORY"
echo "  Disk    : $DISK"
echo "  Storage : $PROXMOX_STORAGE"
echo "  Bridge  : $PROXMOX_BRIDGE"
echo "  Image   : $ROCKY_IMAGE"
echo "  User    : $DEV_USER"
echo

confirm "Create this VM?" "y" || { echo "Cancelled."; exit 0; }

provision_vm
wait_for_ssh "$IP"

VM_IP="$IP"
setup_dev_shell

echo
log_success "Development VM ready:"
echo "  VM ID : $VMID"
echo "  Name  : $NAME"
echo "  IP    : $IP"
echo "  User  : $DEV_USER"
echo "  SSH   : ssh -i ${SSH_PRIVATE_KEY_ADMIN} ${DEV_USER}@${IP}"
echo
log_info "Reconnect to the VM to load the new shell configuration."
