#!/usr/bin/env bash

# ==============================================================================
# SSH / remote execution
# ==============================================================================

get_vm_ip() {
  local ip
  ip=$(
    qm config "$VMID" |
      awk -F'ip=' '/^ipconfig0:/ { split($2, a, ","); print a[1] }' |
      cut -d/ -f1
  )
  [[ -n "$ip" ]] || error "No static IP configured for VM $VMID"
  echo "$ip"
}

remove_stale_ssh_host_key() {
  local ip="$1"
  log_info "Removing any previous SSH host key for $ip..."
  ssh-keygen -f "${HOME}/.ssh/known_hosts" -R "$ip" >/dev/null 2>&1 || true
}

wait_for_ssh() {
  local ip="$1"
  local attempts=$((SSH_TIMEOUT / 2))
  local i

  remove_stale_ssh_host_key "$ip"
  log_info "Waiting for SSH on ${DEV_USER}@${ip} (timeout ${SSH_TIMEOUT}s)..."

  for ((i = 1; i <= attempts; i++)); do
    if ssh \
      -i "$SSH_PRIVATE_KEY_ADMIN" \
      -o BatchMode=yes \
      -o IdentitiesOnly=yes \
      -o StrictHostKeyChecking=accept-new \
      -o ConnectTimeout=3 \
      "${DEV_USER}@${ip}" \
      true 2>/dev/null; then
      echo
      log_success "SSH is available."
      return 0
    fi
    printf '.'
    sleep 2
  done

  echo
  error "SSH did not become available within ${SSH_TIMEOUT} seconds."
}

run_remote() {
  ssh \
    -i "$SSH_PRIVATE_KEY_ADMIN" \
    -o BatchMode=yes \
    -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=accept-new \
    -o ConnectTimeout="${SSH_CONNECT_TIMEOUT}" \
    "${DEV_USER}@${VM_IP}" \
    "$@"
}
