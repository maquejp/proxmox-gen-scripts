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
  run_remote bash -s -- "$project_name" "$DEV_USER" \
    "${DATABASE_ENGINE:-}" "${DB_NAME:-}" "${DB_USER:-}" "${DB_PASS:-}" \
    "${DB_HOST:-127.0.0.1}" "${DB_PORT:-}" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"
DB_ENGINE="$3"
DB_NAME="$4"
DB_USER="$5"
DB_PASS="$6"
DB_HOST="${7:-127.0.0.1}"
DB_PORT="${8:-}"
PROJECT_DIR="/home/${DEV_USER}/${PROJECT_NAME}"

mkdir -p "${PROJECT_DIR}/src"
cd "$PROJECT_DIR"

npm init -y
npm install express
case "$DB_ENGINE" in
  postgresql) npm install pg ;;
  mariadb) npm install mysql2 ;;
  mongodb) npm install mongodb ;;
esac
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

cat > .gitignore <<'EOF'
node_modules/
dist/
.env
EOF

{
  echo "PORT=3000"
  if [ -n "$DB_ENGINE" ]; then
    echo "DB_ENGINE=${DB_ENGINE}"
    echo "DB_HOST=${DB_HOST}"
    echo "DB_PORT=${DB_PORT}"
    echo "DB_NAME=${DB_NAME}"
    echo "DB_USER=${DB_USER}"
    echo "DB_PASS=${DB_PASS}"
  else
    echo "DB_ENGINE=none"
  fi
} > .env
chmod 600 .env

cat > src/index.ts <<'EOF'
import express from "express";
import { getDatabaseHealth } from "./db-health.js";

try {
  process.loadEnvFile();
} catch {
  // .env is optional; systemd may provide the environment instead.
}

const app = express();
const port = Number(process.env.PORT) || 3000;

app.get("/", (_req, res) => {
  res.json({
    message: "Express API is running",
  });
});

app.get("/health", async (_req, res) => {
  const database = await getDatabaseHealth();
  res.json({
    status: database.status === "down" ? "degraded" : "ok",
    database,
  });
});

app.listen(port, "0.0.0.0", () => {
  console.log(`API listening on port ${port}`);
});
EOF

cat > src/db-health.ts <<'EOF'
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);

export type DatabaseHealth = {
  engine: string;
  status: "live" | "down" | "not_configured";
  host?: string;
  port?: number;
  database?: string;
  version?: string;
  latencyMs?: number;
  error?: string;
};

type Connection = {
  host: string;
  port: number;
  database: string;
  user: string;
  password: string;
};

function defaultPort(engine: string): number {
  switch (engine) {
    case "postgresql":
      return 5432;
    case "mariadb":
      return 3306;
    case "mongodb":
      return 27017;
    default:
      return 0;
  }
}

async function postgresqlVersion(connection: Connection): Promise<string> {
  const { Client } = require("pg");
  const client = new Client({
    ...connection,
    connectionTimeoutMillis: 3000,
  });

  try {
    await client.connect();
    const result = await client.query("select version() as version");
    return String(result.rows?.[0]?.version ?? "").trim();
  } finally {
    await client.end().catch(() => undefined);
  }
}

async function mariadbVersion(connection: Connection): Promise<string> {
  const mysql = require("mysql2/promise");
  const client = await mysql.createConnection({
    ...connection,
    connectTimeout: 3000,
  });

  try {
    const [rows] = await client.query("select version() as version");
    return String(rows?.[0]?.version ?? "").trim();
  } finally {
    await client.end().catch(() => undefined);
  }
}

async function mongodbVersion(connection: Connection): Promise<string> {
  const { MongoClient } = require("mongodb");
  const auth = connection.user
    ? `${encodeURIComponent(connection.user)}:${encodeURIComponent(connection.password)}@`
    : "";
  const uri = `mongodb://${auth}${connection.host}:${connection.port}/${encodeURIComponent(connection.database)}`;
  const client = new MongoClient(uri, { serverSelectionTimeoutMS: 3000 });

  try {
    await client.connect();
    const info = await client.db(connection.database).command({ buildInfo: 1 });
    return String(info?.version ?? "").trim();
  } finally {
    await client.close().catch(() => undefined);
  }
}

function readVersion(engine: string, connection: Connection): Promise<string> {
  switch (engine) {
    case "postgresql":
      return postgresqlVersion(connection);
    case "mariadb":
      return mariadbVersion(connection);
    case "mongodb":
      return mongodbVersion(connection);
    default:
      return Promise.reject(new Error(`Unsupported database engine: ${engine}`));
  }
}

export async function getDatabaseHealth(): Promise<DatabaseHealth> {
  const engine = (process.env.DB_ENGINE ?? "none").trim().toLowerCase();

  if (engine === "" || engine === "none") {
    return { engine: "none", status: "not_configured" };
  }

  const host = process.env.DB_HOST ?? "127.0.0.1";
  const port = Number(process.env.DB_PORT) || defaultPort(engine);
  const database = process.env.DB_NAME ?? "";
  const user = process.env.DB_USER ?? "";
  const password = process.env.DB_PASS ?? "";
  const started = Date.now();
  const base = { engine, host, port, database };

  try {
    const version = await readVersion(engine, { host, port, database, user, password });
    return {
      ...base,
      status: "live",
      version,
      latencyMs: Date.now() - started,
    };
  } catch (cause) {
    return {
      ...base,
      status: "down",
      error: cause instanceof Error ? cause.message : String(cause),
      latencyMs: Date.now() - started,
    };
  }
}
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
