#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/lib"

source "${LIB_DIR}/config.sh"
source "${LIB_DIR}/common.sh"

# VMIDs that must never be deleted by this script.
PROTECTED_VMIDS=("${DEFAULT_PROTECTED_VMIDS[@]}")
if [[ -n "${PROTECTED_VMIDS_OVERRIDE:-}" ]]; then
  read -r -a PROTECTED_VMIDS <<< "$PROTECTED_VMIDS_OVERRIDE"
fi

SHUTDOWN_TIMEOUT=60

is_protected() {
  local vmid="$1"
  local protected_vmid
  for protected_vmid in "${PROTECTED_VMIDS[@]}"; do
    [[ "$vmid" == "$protected_vmid" ]] && return 0
  done
  return 1
}

select_vm() {
  local vmid
  echo "Available VMs:" >&2
  echo >&2
  printf "  %-6s %-30s %-10s %s\n" "ID" "NAME" "STATUS" "PROTECTION" >&2
  printf "  %-6s %-30s %-10s %s\n" "------" "------------------------------" "----------" "----------" >&2
  while read -r vmid name status; do
    if is_protected "$vmid"; then
      printf "  %-6s %-30s %-10s %s\n" "$vmid" "$name" "$status" "protected" >&2
    else
      printf "  %-6s %-30s %-10s\n" "$vmid" "$name" "$status" >&2
    fi
  done < <(
    qm list | awk 'NR > 1 {
      vmid=$1; status=$3
      name=""; for (i=4; i<=NF; i++) { name = name (name ? " " : "") $i }
      print vmid, name, status
    }'
  )
  echo >&2

  while true; do
    read -r -p "Enter VMID to delete [q to quit]: " vmid
    if [[ "$vmid" == "q" || "$vmid" == "Q" ]]; then
      echo "Cancelled." >&2
      return 1
    fi
    if [[ -z "$vmid" ]]; then
      echo "VMID cannot be empty." >&2
      continue
    fi
    if [[ ! "$vmid" =~ ^[0-9]+$ ]]; then
      echo "VMID must be numeric." >&2
      continue
    fi
    VMID="$vmid"
    return 0
  done
}

echo "=== Delete development VM ==="
echo

VMID=""
select_vm || exit 0

[[ "$VMID" =~ ^[0-9]+$ ]] || error "VMID must be a number."
(( VMID >= 100 )) || error "VMID must be >= 100."
is_protected "$VMID" && error "VMID $VMID is protected and cannot be deleted."
qm status "$VMID" >/dev/null 2>&1 || error "VM $VMID does not exist."

VM_NAME="$(qm config "$VMID" | awk '/^name:/ {print $2}')"
VM_NAME="${VM_NAME:-unknown}"
VM_STATUS="$(qm status "$VMID" | awk '{print $2}')"

echo
echo "VM selected:"
echo "  ID:      $VMID"
echo "  Name:    $VM_NAME"
echo "  Status:  $VM_STATUS"
echo
log_warn "This will permanently delete the VM and its disks."
echo

confirm "Delete VM $VMID ($VM_NAME)?" "n" || { echo "Cancelled."; exit 0; }

if [[ "$VM_STATUS" == "running" ]]; then
  echo
  log_info "Stopping VM $VMID..."
  if qm shutdown "$VMID" >/dev/null 2>&1; then
    log_info "Waiting for VM $VMID to stop..."
    for ((i = 1; i <= SHUTDOWN_TIMEOUT; i++)); do
      if [[ "$(qm status "$VMID" | awk '{print $2}')" == "stopped" ]]; then
        break
      fi
      sleep 1
    done
    if [[ "$(qm status "$VMID" | awk '{print $2}')" != "stopped" ]]; then
      if confirm "Graceful shutdown timed out. Force stop VM $VMID?" "n"; then
        qm stop "$VMID" >/dev/null 2>&1 || true
      else
        error "VM $VMID did not stop. Aborting deletion."
      fi
    fi
  else
    if confirm "Shutdown request failed. Force stop VM $VMID?" "n"; then
      qm stop "$VMID" >/dev/null 2>&1 || true
    else
      error "Failed to shutdown VM $VMID."
    fi
  fi
fi

log_info "Destroying VM $VMID..."
qm destroy "$VMID" --purge >/dev/null 2>&1 || qm destroy "$VMID" --purge

if qm status "$VMID" >/dev/null 2>&1; then
  error "VM $VMID still exists after deletion."
fi

echo
log_success "VM $VMID ($VM_NAME) has been completely deleted."
