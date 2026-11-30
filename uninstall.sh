#!/usr/bin/env bash
set -euo pipefail

QS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia"
CAELESTIA_CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia"
SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
BACKUP_RECORD="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia-desktop-hud-backup"
# Written by install.sh when it copied a system-wide config into $QS_DIR.
SEEDED_MARKER="$QS_DIR/.seeded-from-system"

AUTO_YES=0

usage() {
    cat <<'EOF'
Usage: ./uninstall.sh [OPTIONS]

Remove Caelestia Desktop HUD and restore the files that install.sh backed up.

Options:
  -y, --yes          Non-interactive mode (assume yes to prompts)
  -h, --help         Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes) AUTO_YES=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1"; usage; exit 1 ;;
    esac
done

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  !\033[0m %s\n' "$*"; }

if command -v systemctl >/dev/null 2>&1; then
    info "Disabling caelestia-depth-preload.service..."
    systemctl --user disable --now caelestia-depth-preload.service >/dev/null 2>&1 || true
    rm -f "$SYSTEMD_USER_DIR/caelestia-depth-preload.service"
    systemctl --user daemon-reload >/dev/null 2>&1 || true
    ok "Service removed"
fi

if [[ -f "$BACKUP_RECORD" ]]; then
    BACKUP_DIR="$(cat "$BACKUP_RECORD")"
    if [[ -d "$BACKUP_DIR" ]]; then
        info "Restoring backup from $BACKUP_DIR..."
        for f in DepthClock DesktopAgenda DesktopLyrics DesktopNowPlaying DesktopSectionHeader DesktopSystem DesktopTodo DesktopWeather GithubActivity; do
            rm -f "$QS_DIR/modules/background/$f.qml"
        done
        for f in depth_analyse depth_preload github_activity sys_metrics; do
            rm -f "$QS_DIR/scripts/$f.py"
        done
        rm -f "$QS_DIR/assets/shigurepls.webp" "$QS_DIR/assets/konatapls.gif"

        [[ -d "$BACKUP_DIR/modules/background" ]] && cp -af "$BACKUP_DIR/modules/background/"* "$QS_DIR/modules/background/" 2>/dev/null || true
        [[ -d "$BACKUP_DIR/scripts" ]] && cp -af "$BACKUP_DIR/scripts/"* "$QS_DIR/scripts/" 2>/dev/null || true
        [[ -f "$BACKUP_DIR/caelestia-shell.json" ]] && cp -af "$BACKUP_DIR/caelestia-shell.json" "$CAELESTIA_CFG_DIR/shell.json"
        [[ -f "$BACKUP_DIR/qs-shell.json" ]] && cp -af "$BACKUP_DIR/qs-shell.json" "$QS_DIR/shell.json"
        rm -f "$BACKUP_RECORD"
        ok "Original files restored"
    else
        warn "Backup directory $BACKUP_DIR missing; nothing restored automatically."
    fi
else
    warn "No backup record found at $BACKUP_RECORD."
fi

# If install.sh had to copy a system-wide (e.g. pacman) config into the user's
# config dir, that copy now shadows the packaged one. Offer to remove it so the
# packaged shell (and its updates) is used again. Only ever done for a copy that
# install.sh itself created (marker present), never for a user's own config.
if [[ -f "$SEEDED_MARKER" && -d "$QS_DIR" && ! -L "$QS_DIR" ]]; then
    remove_copy=0
    if (( AUTO_YES == 1 )); then
        remove_copy=1
    elif [[ -t 0 ]]; then
        read -r -p "Remove the user-level copy of Caelestia at $QS_DIR created by install.sh? [y/N] " reply || reply=""
        [[ "$reply" =~ ^[Yy]([Ee][Ss])?$ ]] && remove_copy=1
    fi

    if (( remove_copy == 1 )); then
        rm -rf -- "$QS_DIR"
        ok "Removed $QS_DIR; the system-wide Caelestia config is used again"
    else
        warn "Kept $QS_DIR; it still shadows the system-wide config. Remove it manually (or re-run with -y) to use the packaged one."
    fi
fi

if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    qs -c caelestia kill >/dev/null 2>&1 || true
    sleep 0.5
    setsid caelestia shell -d >/dev/null 2>&1 < /dev/null &
    ok "Caelestia restarted"
fi
