#!/usr/bin/env bash

# ==============================================================================
# Express + TypeScript application scaffold
# ==============================================================================

create_express_project() {
  local project_name="$1"

  if run_remote test -e "/home/${DEV_USER}/${project_name}"; then
    error "Project directory already exists on VM: /home/${DEV_USER}/${project_name}"
  fi

  log_info "Creating Express project '${project_name}'..."
  run_remote bash -s -- "$project_name" "$DEV_USER" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"
PROJECT_DIR="/home/${DEV_USER}/${PROJECT_NAME}"

mkdir -p "${PROJECT_DIR}/src"
cd "$PROJECT_DIR"

npm init -y
npm install express
npm install --save-dev @types/express @types/node tsx typescript

node <<'NODE'
const fs = require("fs");

const packageJson = JSON.parse(fs.readFileSync("package.json", "utf8"));

packageJson.scripts = {
  dev: "tsx watch src/index.ts",
  build: "tsc",
  start: "node dist/index.js"
};

packageJson.type = "module";

fs.writeFileSync(
  "package.json",
  JSON.stringify(packageJson, null, 2) + "\n"
);
NODE

cat > tsconfig.json <<'EOF'
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "NodeNext",
    "moduleResolution": "NodeNext",
    "outDir": "dist",
    "rootDir": "src",
    "strict": true,
    "esModuleInterop": true,
    "skipLibCheck": true
  },
  "include": ["src"]
}
EOF

cat > src/index.ts <<'EOF'
import express from "express";

const app = express();
const port = Number(process.env.PORT) || 3000;

app.get("/", (_req, res) => {
  res.json({
    message: "Express API is running",
  });
});

app.listen(port, "0.0.0.0", () => {
  console.log(`API listening on port ${port}`);
});
EOF

cat <<EOF | sudo tee "/etc/systemd/system/${PROJECT_NAME}.service" >/dev/null
[Unit]
Description=Express Backend API (${PROJECT_NAME})
After=network.target

[Service]
Type=simple
User=${DEV_USER}
WorkingDirectory=${PROJECT_DIR}
ExecStart=/usr/bin/npm run dev
Restart=always
Environment=PORT=3000
Environment=NODE_ENV=development

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable "${PROJECT_NAME}.service"
sudo systemctl start "${PROJECT_NAME}.service"
REMOTE

  log_success "Express project created."
}
