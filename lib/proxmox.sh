#!/usr/bin/env bash

# ==============================================================================
# Proxmox VM provisioning
# ==============================================================================

validate_vmid() {
  if [[ ! "$VMID" =~ ^[0-9]+$ ]]; then
    error "VMID must be numeric: $VMID"
  fi
  if (( VMID < 100 || VMID > 999999999 )); then
    error "Invalid VMID: $VMID"
  fi
}

validate_vmid_available() {
  validate_vmid
  if qm status "$VMID" &>/dev/null; then
    error "VMID $VMID is already in use"
  fi
}

validate_ip() {
  local ip="$1"
  local IFS=.
  local o1 o2 o3 o4
  read -r o1 o2 o3 o4 <<< "$ip"
  if [[ -z "${o1:-}" || -z "${o2:-}" || -z "${o3:-}" || -z "${o4:-}" ]] ||
     ! [[ "$o1" =~ ^[0-9]+$ && "$o2" =~ ^[0-9]+$ && "$o3" =~ ^[0-9]+$ && "$o4" =~ ^[0-9]+$ ]] ||
     (( o1 > 255 || o2 > 255 || o3 > 255 || o4 > 255 )); then
    error "Invalid IPv4 address: $ip"
  fi
}

validate_ip_not_configured() {
  local ip="$1"
  local vmid
  while read -r vmid; do
    [[ -z "$vmid" ]] && continue
    if qm config "$vmid" | grep -qE "^ipconfig[0-9]+:.*ip=${ip}(/|,|$)"; then
      error "IP $ip is already configured for VM $vmid"
    fi
  done < <(qm list | awk 'NR > 1 {print $1}')
}

validate_cores() {
  if [[ ! "$CORES" =~ ^[1-9][0-9]*$ ]]; then
    error "Invalid CPU core count: $CORES"
  fi
}

validate_disk() {
  if [[ ! "$DISK" =~ ^[1-9][0-9]*[GgTt]$ ]]; then
    error "Invalid disk size: $DISK (expected e.g. 20G)"
  fi
}

memory_to_mib() {
  local value="$1"
  if [[ "$value" =~ ^([0-9]+)[Gg]$ ]]; then
    echo $((BASH_REMATCH[1] * 1024)); return
  fi
  if [[ "$value" =~ ^([0-9]+)[Gg][iI][bB]$ ]]; then
    echo $((BASH_REMATCH[1] * 1024)); return
  fi
  if [[ "$value" =~ ^[0-9]+$ ]]; then
    echo "$value"; return
  fi
  if [[ "$value" =~ ^([0-9]+)[Mm][iI]?[bB]?$ ]]; then
    echo "${BASH_REMATCH[1]}"; return
  fi
  error "Invalid memory size: $value (expected e.g. 16G or 16384)"
}

download_rocky_image() {
  local target_path="$1"
  local target_dir
  target_dir="$(dirname "$target_path")"

  log_info "Creating target directory: $target_dir"
  mkdir -p "$target_dir"

  log_info "Downloading Rocky Linux image from ${ROCKY_IMAGE_DOWNLOAD_URL}..."
  if command -v wget &>/dev/null; then
    if ! wget -O "$target_path" "${ROCKY_IMAGE_DOWNLOAD_URL}"; then
      rm -f "$target_path"
      error "Failed to download Rocky Linux image from ${ROCKY_IMAGE_DOWNLOAD_URL}"
    fi
  elif command -v curl &>/dev/null; then
    if ! curl -fL -o "$target_path" "${ROCKY_IMAGE_DOWNLOAD_URL}"; then
      rm -f "$target_path"
      error "Failed to download Rocky Linux image from ${ROCKY_IMAGE_DOWNLOAD_URL}"
    fi
  else
    error "Neither wget nor curl is available to download the Rocky Linux image."
  fi

  log_success "Rocky Linux image downloaded to $target_path"
}

validate_rocky_image() {
  if [[ ! -f "$ROCKY_IMAGE" ]]; then
    log_warn "Rocky Linux image not found at: $ROCKY_IMAGE"
    if confirm "Download the image now to $ROCKY_IMAGE?" "y"; then
      download_rocky_image "$ROCKY_IMAGE"
    else
      error "Rocky Linux image not found: $ROCKY_IMAGE"
    fi
  fi
}

validate_ssh_admin_key() {
  [[ -f "$SSH_PRIVATE_KEY_ADMIN" ]] || error "SSH admin private key not found: $SSH_PRIVATE_KEY_ADMIN"
  [[ -r "$SSH_PRIVATE_KEY_ADMIN" ]] || error "SSH admin private key not readable: $SSH_PRIVATE_KEY_ADMIN"
  [[ -f "$SSH_PUBLIC_KEY_ADMIN" ]] || error "SSH admin public key not found: $SSH_PUBLIC_KEY_ADMIN"
  [[ -r "$SSH_PUBLIC_KEY_ADMIN" ]] || error "SSH admin public key not readable: $SSH_PUBLIC_KEY_ADMIN"
}

create_vm() {
  log_info "Creating VM $VMID ($NAME)..."
  qm create "$VMID" \
    --name "$NAME" \
    --machine "$PROXMOX_MACHINE" \
    --bios "$PROXMOX_BIOS" \
    --memory "$MEMORY_MIB" \
    --cores "$CORES" \
    --cpu "$PROXMOX_CPU" \
    --net0 "virtio,bridge=${PROXMOX_BRIDGE},firewall=1" \
    --ostype "$PROXMOX_OS_TYPE" \
    --agent enabled=1
  log_success "VM $VMID created."
}

configure_disk() {
  log_info "Importing Rocky Linux image..."
  qm importdisk "$VMID" "$ROCKY_IMAGE" "$PROXMOX_STORAGE"
  log_info "Configuring VM disk..."
  qm set "$VMID" --scsihw virtio-scsi-single
  qm set "$VMID" --scsi0 "${PROXMOX_STORAGE}:vm-${VMID}-disk-0,iothread=1"
  qm resize "$VMID" scsi0 "$DISK"
  qm set "$VMID" --boot "order=scsi0"
  log_success "Disk configured."
}

configure_cloud_init() {
  log_info "Configuring Cloud-Init..."
  qm set "$VMID" \
    --ide2 "${PROXMOX_STORAGE}:cloudinit" \
    --ciuser "$DEV_USER" \
    --sshkeys "$SSH_PUBLIC_KEY_ADMIN" \
    --ipconfig0 "ip=${IP}/24,gw=${PROXMOX_GATEWAY}"
  qm cloudinit update "$VMID"
  log_success "Cloud-Init configured."
}

start_vm() {
  log_info "Starting VM $VMID..."
  qm start "$VMID"
  log_success "VM $VMID started."
}

provision_vm() {
  validate_vmid_available
  validate_ip "$IP"
  validate_ip_not_configured "$IP"
  validate_rocky_image
  validate_cores
  validate_disk
  validate_ssh_admin_key

  MEMORY_MIB=$(memory_to_mib "$MEMORY")

  create_vm
  configure_disk
  configure_cloud_init
  start_vm
}
