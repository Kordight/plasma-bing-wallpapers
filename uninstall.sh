#!/usr/bin/env bash
set -Eeuo pipefail

APP_NAME="plasma-bing-wallpapers"
PLUGIN_ID="io.github.kordight.bingwallpapers"
BIN_PATH="${HOME}/.local/bin/${APP_NAME}"
SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/${APP_NAME}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/${APP_NAME}"
PURGE=false

for arg in "$@"; do
    case "$arg" in
        --purge) PURGE=true ;;
        -h|--help)
            echo "Usage: $0 [--purge]"
            echo "  --purge  Also remove cached wallpapers and configuration"
            exit 0
            ;;
    esac
done

if command -v systemctl >/dev/null 2>&1; then
    systemctl --user disable --now "${APP_NAME}.timer" 2>/dev/null || true
    rm -f "${SYSTEMD_USER_DIR}/${APP_NAME}.service" "${SYSTEMD_USER_DIR}/${APP_NAME}.timer"
    systemctl --user daemon-reload || true
fi

if command -v kpackagetool6 >/dev/null 2>&1; then
    kpackagetool6 --type "Plasma/Wallpaper" --remove "${PLUGIN_ID}" 2>/dev/null || true
    kpackagetool6 --type "Plasma/Applet" --remove "${PLUGIN_ID}" 2>/dev/null || true
fi

rm -f "${BIN_PATH}"

if [[ "${PURGE}" == "true" ]]; then
    rm -rf "${DATA_DIR}" "${CONFIG_DIR}"
    echo "==> Purged cached wallpapers and configuration."
fi

echo "==> Plasma Bing Wallpapers uninstalled."
