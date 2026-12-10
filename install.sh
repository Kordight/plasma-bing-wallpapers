#!/usr/bin/env bash
set -Eeuo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="plasma-bing-wallpapers"
PLUGIN_ID="io.github.kordight.bingwallpapers"
BIN_DIR="${HOME}/.local/bin"
SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
NO_RUN=false

for arg in "$@"; do
    case "$arg" in
        --no-run) NO_RUN=true ;;
        -h|--help)
            echo "Usage: $0 [--no-run]"
            echo "  --no-run  Install files and enable timer without running an immediate update"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 2
            ;;
    esac
done

echo "==> Installing CLI engine to ${BIN_DIR}/${APP_NAME}"
mkdir -p "${BIN_DIR}"
install -m 0755 "${REPO_DIR}/bin/${APP_NAME}" "${BIN_DIR}/${APP_NAME}"

install_kpackage() {
    local pkg_type="$1"
    local pkg_src="$2"
    local label="$3"

    if ! command -v kpackagetool6 >/dev/null 2>&1; then
        echo "Warning: kpackagetool6 not found; skipping ${label}" >&2
        return 0
    fi

    echo "==> Installing ${label} (${PLUGIN_ID})"
    if kpackagetool6 --type "${pkg_type}" --show "${PLUGIN_ID}" >/dev/null 2>&1; then
        kpackagetool6 --type "${pkg_type}" --upgrade "${pkg_src}"
        UPGRADED_KPACKAGE=true
    else
        kpackagetool6 --type "${pkg_type}" --install "${pkg_src}"
    fi
}

UPGRADED_KPACKAGE=false
install_kpackage "Plasma/Wallpaper" "${REPO_DIR}/plasma/wallpaper/${PLUGIN_ID}" "Plasma Wallpaper Plugin"
install_kpackage "Plasma/Applet" "${REPO_DIR}/plasma/applet/${PLUGIN_ID}" "Plasma Companion Applet"

echo "==> Installing systemd user service and timer (${APP_NAME})"
mkdir -p "${SYSTEMD_USER_DIR}"
install -m 0644 "${REPO_DIR}/systemd/${APP_NAME}.service" "${SYSTEMD_USER_DIR}/${APP_NAME}.service"
install -m 0644 "${REPO_DIR}/systemd/${APP_NAME}.timer" "${SYSTEMD_USER_DIR}/${APP_NAME}.timer"

if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload

    # Disable legacy bing-wallpapers timer if present, without deleting legacy files
    if systemctl --user list-unit-files bing-wallpapers.timer --no-legend 2>/dev/null | grep -q "bing-wallpapers.timer"; then
        echo "==> Disabling legacy bing-wallpapers.timer (legacy files preserved)"
        systemctl --user disable --now bing-wallpapers.timer 2>/dev/null || true
    fi

    systemctl --user enable "${APP_NAME}.timer"
    systemctl --user restart "${APP_NAME}.timer"
fi

if [[ "${NO_RUN}" == "false" && -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    echo "==> Running initial update"
    "${BIN_DIR}/${APP_NAME}" update --force
fi

echo "==> Done! Plasma Bing Wallpapers is installed and active."
echo "    - Desktop settings: Right-click desktop -> Desktop and Wallpaper -> Bing Dynamic Wallpapers"
echo "    - Panel/Tray widget: Add Widgets -> Bing Wallpapers (or System Tray Settings -> Entries)"
if [[ "${UPGRADED_KPACKAGE}" == "true" ]]; then
    echo "    - Note: Plasma caches QML in memory. Run 'systemctl --user restart plasma-plasmashell.service' if upgrading an active plugin."
fi
