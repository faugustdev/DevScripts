#!/usr/bin/env bash

# Copyright (c) 2021-2026 community-scripts ORG
# Author: Francisco August (faugustdev)
# License: MIT | https://github.com/community-scripts/DevScripts/raw/main/LICENSE
# Source: https://github.com/riffado/riffado

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

msg_info "Installing Dependencies"
$STD apt install -y git
msg_ok "Installed Dependencies"

setup_ffmpeg
PG_VERSION="16" setup_postgresql
PG_DB_NAME="riffado" PG_DB_USER="riffado" PG_DB_CREDS_FILE="/dev/null" setup_postgresql_db
fetch_and_deploy_gh_release "riffado" "riffado/riffado" "tarball"
NODE_VERSION="22" NODE_MODULE="pnpm@$(grep -oP 'pnpm@\K[0-9.]+' /opt/riffado/Dockerfile)" setup_nodejs

msg_info "Building Riffado"
cd /opt/riffado
# fumadocs-mdx lastModified plugin shells out to git log during build
$STD git init
$STD git add content/docs
$STD git -c user.name=Riffado -c user.email=build@localhost commit -m "init"
$STD pnpm install --frozen-lockfile
# Raise Next.js 16 proxy body buffer limit from 10MB default to match Riffado's 500MB upload limit
grep -q "proxyClientMaxBodySize" next.config.ts || sed -i 's/output: "standalone",/output: "standalone", experimental: { proxyClientMaxBodySize: "500mb" },/' next.config.ts
NEXT_TELEMETRY_DISABLED=1 $STD pnpm build
cp -r .next/static .next/standalone/.next/
cp -r public .next/standalone/
msg_ok "Built Riffado"

msg_info "Configuring Riffado"
mkdir -p /opt/riffado_data/audio
cat <<EOF >/opt/riffado_data/.env
NODE_ENV=production
PORT=3000
HOSTNAME=0.0.0.0
NEXT_TELEMETRY_DISABLED=1
DATABASE_URL=postgresql://riffado:${PG_DB_PASS}@localhost:5432/riffado
BETTER_AUTH_SECRET=$(openssl rand -hex 32)
ENCRYPTION_KEY=$(openssl rand -hex 32)
APP_URL=http://${LOCAL_IP}:3000
DISABLE_REGISTRATION=false
DEFAULT_STORAGE_TYPE=local
LOCAL_STORAGE_PATH=/opt/riffado_data/audio
WHISPER_COMPRESS=auto
WHISPER_REQUEST_TIMEOUT_MS=3600000
EOF
chmod 600 /opt/riffado_data/.env
DATABASE_URL="$(sed -n 's/^DATABASE_URL=//p' /opt/riffado_data/.env)" $STD node src/db/migrate-idempotent.ts
rm -rf node_modules .next/cache .git ~/.local/share/pnpm/store ~/.cache/pnpm
msg_ok "Configured Riffado"

msg_info "Creating Service"
cat <<EOF >/etc/systemd/system/riffado.service
[Unit]
Description=Riffado
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=/opt/riffado/.next/standalone
EnvironmentFile=/opt/riffado_data/.env
ExecStart=/usr/bin/node server.js
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
systemctl enable -q --now riffado
msg_ok "Created Service"

motd_ssh
customize
cleanup_lxc
