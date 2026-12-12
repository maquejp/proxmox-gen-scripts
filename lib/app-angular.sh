#!/usr/bin/env bash

# ==============================================================================
# Angular application scaffold
# ==============================================================================

create_angular_project() {
  local project_name="$1"

  log_info "Creating Angular project '${project_name}'..."
  run_remote bash -s -- "$project_name" "$DEV_USER" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"

cd "/home/${DEV_USER}"

npx @angular/cli@latest new \
  "$PROJECT_NAME" \
  --routing \
  --style css \
  --skip-git \
  --skip-install \
  --defaults

cd "/home/${DEV_USER}/${PROJECT_NAME}"

python3 -c "
import json
p = 'package.json'
with open(p) as f:
    data = json.load(f)
data.setdefault('scripts', {})['start'] = 'ng serve --host 0.0.0.0'
with open(p, 'w') as f:
    json.dump(data, f, indent=2)
    f.write('\n')
"
REMOTE
  log_success "Angular project created."
}
