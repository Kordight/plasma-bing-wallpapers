#!/usr/bin/env bash
set -Eeuo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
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

echo "==> Installing CLI engine to ${BIN_DIR}/bing-wallpapers"
mkdir -p "${BIN_DIR}"
install -m 0755 "${REPO_DIR}/bin/bing-wallpapers" "${BIN_DIR}/bing-wallpapers"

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
    else
        kpackagetool6 --type "${pkg_type}" --install "${pkg_src}"
    fi
}

install_kpackage "Plasma/Wallpaper" "${REPO_DIR}/plasma/wallpaper/${PLUGIN_ID}" "Plasma Wallpaper Plugin"
install_kpackage "Plasma/Applet" "${REPO_DIR}/plasma/applet/${PLUGIN_ID}" "Plasma Companion Applet"

echo "==> Installing systemd user service and timer"
mkdir -p "${SYSTEMD_USER_DIR}"
install -m 0644 "${REPO_DIR}/systemd/bing-wallpapers.service" "${SYSTEMD_USER_DIR}/bing-wallpapers.service"
install -m 0644 "${REPO_DIR}/systemd/bing-wallpapers.timer" "${SYSTEMD_USER_DIR}/bing-wallpapers.timer"

if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload
    systemctl --user enable bing-wallpapers.timer
    systemctl --user restart bing-wallpapers.timer
fi

if [[ "${NO_RUN}" == "false" && -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    echo "==> Running initial update & cache migration"
    "${BIN_DIR}/bing-wallpapers" update --force
fi

echo "==> Done! Bing Dynamic Wallpapers is installed and active."
echo "    - Desktop settings: Right-click desktop -> Desktop and Wallpaper -> Bing Dynamic Wallpapers"
echo "    - Panel/Tray widget: Add Widgets -> Bing Wallpapers (or System Tray Settings -> Entries)"
