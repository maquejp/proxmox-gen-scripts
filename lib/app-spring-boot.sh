#!/usr/bin/env bash

# ==============================================================================
# Spring Boot application scaffold
# ==============================================================================

SPRING_BOOT_VERSION="4.1.1"

create_spring_boot_project() {
  local project_name="$1"

  if run_remote test -e "/home/${DEV_USER}/${project_name}"; then
    error "Project directory already exists on VM: /home/${DEV_USER}/${project_name}"
  fi

  log_info "Creating Spring Boot project '${project_name}'..."
  run_remote bash -s -- "$project_name" "$DEV_USER" "$SPRING_BOOT_VERSION" <<'REMOTE'
set -euo pipefail
PROJECT_NAME="$1"
DEV_USER="$2"
SPRING_BOOT_VERSION="$3"
PROJECT_DIR="/home/${DEV_USER}/${PROJECT_NAME}"

generate() {
  local boot_version="$1"
  local output="$2"
  local args=(
    --data-urlencode "type=maven-project"
    --data-urlencode "language=java"
    --data-urlencode "baseDir=${PROJECT_NAME}"
    --data-urlencode "groupId=com.example"
    --data-urlencode "artifactId=${PROJECT_NAME}"
    --data-urlencode "name=${PROJECT_NAME}"
    --data-urlencode "description=Spring Boot application"
    --data-urlencode "packageName=com.example.app"
    --data-urlencode "packaging=jar"
    --data-urlencode "javaVersion=25"
    --data-urlencode "dependencies=web"
  )

  if [[ -n "$boot_version" ]]; then
    args+=(--data-urlencode "bootVersion=${boot_version}")
  fi

  curl -fsSL -G "${args[@]}" "https://start.spring.io/starter.zip" -o "$output"
}

if ! generate "$SPRING_BOOT_VERSION" "/tmp/${PROJECT_NAME}.zip"; then
  echo "Spring Boot ${SPRING_BOOT_VERSION} is not available, using the current default..." >&2
  generate "" "/tmp/${PROJECT_NAME}.zip"
fi

mkdir -p "/home/${DEV_USER}"

unzip -q \
  "/tmp/${PROJECT_NAME}.zip" \
  -d "/home/${DEV_USER}"

rm -f "/tmp/${PROJECT_NAME}.zip"

cd "$PROJECT_DIR"

chmod +x mvnw

mkdir -p "src/main/java/com/example/app"

cat > "src/main/java/com/example/app/ApiController.java" <<'EOF'
package com.example.app;

import java.util.Map;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ApiController {

  @GetMapping("/")
  public Map<String, String> index() {
    return Map.of("message", "Spring Boot API is running");
  }
}
EOF

cat <<EOF | sudo tee "/etc/systemd/system/${PROJECT_NAME}.service" >/dev/null
[Unit]
Description=Spring Boot Backend API (${PROJECT_NAME})
After=network.target

[Service]
Type=simple
User=${DEV_USER}
WorkingDirectory=${PROJECT_DIR}
ExecStart=/usr/bin/mvn spring-boot:run
Restart=always
Environment=JAVA_HOME=/usr/lib/jvm/java-25-openjdk
Environment=SERVER_PORT=8080

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable "${PROJECT_NAME}.service"
sudo systemctl start "${PROJECT_NAME}.service"
REMOTE

  log_success "Spring Boot project created."
}
