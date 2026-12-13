#!/usr/bin/env bash

# ==============================================================================
# Vite + React application scaffold
# ==============================================================================

create_react_project() {
  local project_name="$1"

  log_info "Creating Vite + React project '${project_name}'..."
  run_remote bash -s -- "$project_name" "$DEV_USER" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"

cd "/home/${DEV_USER}"

npm create vite@latest \
  "$PROJECT_NAME" \
  -- \
  --template react-ts

cd "/home/${DEV_USER}/${PROJECT_NAME}"

python3 -c "
import json
p = 'package.json'
with open(p) as f:
    data = json.load(f)
scripts = data.setdefault('scripts', {})
scripts['dev'] = 'vite --host 0.0.0.0'
scripts['start'] = 'vite --host 0.0.0.0'
with open(p, 'w') as f:
    json.dump(data, f, indent=2)
    f.write('\n')
"
REMOTE
  log_success "Vite + React project created."
}
