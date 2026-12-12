#!/usr/bin/env bash
_CS_DEFAULT_URL="https://raw.githubusercontent.com/faugustdev/DevScripts/main"
_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")
# Copyright (c) 2021-2026 community-scripts ORG
# Author: Francisco August (faugustdev)
# License: MIT | https://github.com/community-scripts/DevScripts/raw/main/LICENSE
# Source: https://github.com/riffado/riffado

APP="Riffado"
var_tags="${var_tags:-ai;transcription;audio}"
var_cpu="${var_cpu:-2}"
var_ram="${var_ram:-4096}"
var_disk="${var_disk:-10}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
#var_arm64="${var_arm64:-no}" # unset = ask the user; set yes/no only when verified
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -d /opt/riffado ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi

  if check_for_gh_release "riffado" "riffado/riffado"; then
    msg_info "Stopping Riffado"
    systemctl stop riffado
    msg_ok "Stopped Riffado"

    CLEAN_INSTALL=1 fetch_and_deploy_gh_release "riffado" "riffado/riffado" "tarball"
    NODE_VERSION="22" NODE_MODULE="pnpm@$(grep -oP 'pnpm@\K[0-9.]+' /opt/riffado/Dockerfile)" setup_nodejs

    msg_info "Building Riffado"
    cd /opt/riffado
    $STD git init
    $STD git add content/docs
    $STD git -c user.name=Riffado -c user.email=build@localhost commit -m "init"
    $STD pnpm install --frozen-lockfile
    grep -q "proxyClientMaxBodySize" next.config.ts || sed -i 's/output: "standalone",/output: "standalone", experimental: { proxyClientMaxBodySize: "500mb" },/' next.config.ts
    NEXT_TELEMETRY_DISABLED=1 $STD pnpm build
    cp -r .next/static .next/standalone/.next/
    cp -r public .next/standalone/
    DATABASE_URL="$(sed -n 's/^DATABASE_URL=//p' /opt/riffado_data/.env)" $STD node src/db/migrate-idempotent.ts
    rm -rf node_modules .next/cache .git ~/.local/share/pnpm/store ~/.cache/pnpm
    msg_ok "Built Riffado"

    msg_info "Starting Riffado"
    systemctl start riffado
    msg_ok "Started Riffado"
    msg_ok "Updated successfully!"
  fi
  exit
}

start
build_container
description

msg_ok "Completed Successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}http://${IP}:3000${CL}"
