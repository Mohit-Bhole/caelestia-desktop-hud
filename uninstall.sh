#!/usr/bin/env bash
set -Eeuo pipefail

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

QS_DIR="$CONFIG_HOME/quickshell/caelestia"
CAELESTIA_CFG_DIR="$CONFIG_HOME/caelestia"

SYSTEMD_USER_DIR="$CONFIG_HOME/systemd/user"
SERVICE_FILE="$SYSTEMD_USER_DIR/caelestia-depth-preload.service"
SERVICE_WANTS="$SYSTEMD_USER_DIR/default.target.wants/caelestia-depth-preload.service"

BACKUP_RECORD="$STATE_HOME/caelestia-desktop-hud-backup"
SEEDED_MARKER="$QS_DIR/.seeded-from-system"

AUTO_YES=0
CHANGED=0
RESTORE_FAILED=0
BACKUP_DIR=""

usage() {
    cat <<'EOF'
Usage: ./uninstall.sh [OPTIONS]

Remove Caelestia Desktop HUD and restore backed-up files.

Options:
  -y, --yes       Non-interactive mode
  -h, --help      Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes)
            AUTO_YES=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

info() {
    printf '\033[1;34m==>\033[0m %s\n' "$*"
}

ok() {
    printf '\033[1;32m  ✓\033[0m %s\n' "$*"
}

warn() {
    printf '\033[1;33m  !\033[0m %s\n' "$*"
}

err() {
    printf '\033[1;31m  ✗\033[0m %s\n' "$*" >&2
}

confirm() {
    local prompt="$1"
    local reply=""

    if (( AUTO_YES == 1 )); then
        return 0
    fi

    if [[ ! -t 0 ]]; then
        return 1
    fi

    read -r -p "$prompt [y/N] " reply || reply=""

    [[ "$reply" =~ ^[Yy]([Ee][Ss])?$ ]]
}

remove_service() {
    local service_active=0

    if command -v systemctl >/dev/null 2>&1; then
        if systemctl --user is-active --quiet caelestia-depth-preload.service ||
           systemctl --user is-enabled --quiet caelestia-depth-preload.service; then
            service_active=1
        fi
    fi

    if [[ -e "$SERVICE_FILE" || -L "$SERVICE_WANTS" ]] ||
       (( service_active == 1 )); then

        CHANGED=1

        info "Removing depth preload service..."

        if command -v systemctl >/dev/null 2>&1; then
            if ! systemctl --user disable --now \
                caelestia-depth-preload.service >/dev/null 2>&1; then
                warn "Could not completely disable the service."
            fi
        fi

        rm -f -- "$SERVICE_FILE" "$SERVICE_WANTS"

        if command -v systemctl >/dev/null 2>&1; then
            systemctl --user daemon-reload ||
                warn "Systemd daemon reload failed."
        fi

        ok "Service removed"
    fi
}

remove_hud_files() {
    local f

    for f in \
        DepthClock \
        DesktopAgenda \
        DesktopLyrics \
        DesktopNowPlaying \
        DesktopSectionHeader \
        DesktopSystem \
        DesktopTodo \
        DesktopWeather \
        GithubActivity
    do
        rm -f -- "$QS_DIR/modules/background/$f.qml"
    done

    for f in \
        depth_analyse \
        depth_preload \
        github_activity \
        sys_metrics
    do
        rm -f -- "$QS_DIR/scripts/$f.py"
    done

    rm -f -- \
        "$QS_DIR/assets/shigurepls.webp" \
        "$QS_DIR/assets/konatapls.gif"
}

restore_directory() {
    local source="$1"
    local destination="$2"

    [[ -d "$source" ]] || return 0

    mkdir -p "$destination"

    # Include hidden files as well.
    cp -a -- "$source/." "$destination/"
}

restore_backup() {
    if [[ ! -f "$BACKUP_RECORD" ]]; then
        warn "No backup record found at $BACKUP_RECORD."
        return 0
    fi

    # Read and retain the backup path for later cleanup.
    IFS= read -r BACKUP_DIR < "$BACKUP_RECORD" || true

    if [[ -z "$BACKUP_DIR" || ! -d "$BACKUP_DIR" ]]; then
        err "Backup directory is missing. Nothing restored."
        return 1
    fi

    # Only trust backup directories created inside QS_DIR.
    if [[ "$(dirname -- "$BACKUP_DIR")" != "$QS_DIR" ||
          "$(basename -- "$BACKUP_DIR")" != .backup-desktop-hud-* ]]; then
        err "Invalid backup directory path: $BACKUP_DIR"
        return 1
    fi

    info "Restoring backup from $BACKUP_DIR..."

    if ! remove_hud_files; then
        warn "Could not remove all HUD files."
        RESTORE_FAILED=1
    fi

    if ! restore_directory \
        "$BACKUP_DIR/modules/background" \
        "$QS_DIR/modules/background"; then
        warn "Failed to restore background modules."
        RESTORE_FAILED=1
    fi

    if ! restore_directory \
        "$BACKUP_DIR/scripts" \
        "$QS_DIR/scripts"; then
        warn "Failed to restore scripts."
        RESTORE_FAILED=1
    fi

    if [[ -f "$BACKUP_DIR/caelestia-shell.json" ]]; then
        if ! cp -af -- \
            "$BACKUP_DIR/caelestia-shell.json" \
            "$CAELESTIA_CFG_DIR/shell.json"; then
            warn "Failed to restore Caelestia shell.json."
            RESTORE_FAILED=1
        fi
    fi

    if [[ -f "$BACKUP_DIR/qs-shell.json" ]]; then
        if ! cp -af -- \
            "$BACKUP_DIR/qs-shell.json" \
            "$QS_DIR/shell.json"; then
            warn "Failed to restore Quickshell shell.json."
            RESTORE_FAILED=1
        fi
    fi

    if (( RESTORE_FAILED == 1 )); then
        err "Restoration incomplete. Backups have been preserved."
        return 1
    fi

    CHANGED=1
    ok "Original files restored"

    # Do not delete BACKUP_RECORD here.
    # cleanup_backup() needs the retained BACKUP_DIR.
    return 0
}

remove_seeded_config() {
    [[ -f "$SEEDED_MARKER" ]] || return 0
    [[ -d "$QS_DIR" && ! -L "$QS_DIR" ]] || return 0

    info "A system-wide Caelestia configuration was copied here:"
    info "$QS_DIR"

    if confirm "Remove this user-level copy and use the system-wide configuration again?"; then
        rm -rf -- "$QS_DIR"
        CHANGED=1
        ok "User-level copy removed"
    else
        warn "Kept the user-level copy."
        warn "It will continue to shadow the system-wide Caelestia configuration."
    fi
}

cleanup_backup() {
    if [[ -z "$BACKUP_DIR" ]]; then
        return 0
    fi

    # Validate the path before deleting anything.
    if [[ "$(dirname -- "$BACKUP_DIR")" != "$QS_DIR" ||
          "$(basename -- "$BACKUP_DIR")" != .backup-desktop-hud-* ]]; then
        err "Refusing to clean up an untrusted backup path."
        return 1
    fi

    if [[ -d "$BACKUP_DIR" ]]; then
        info "Removing backup directory..."

        if ! rm -rf -- "$BACKUP_DIR"; then
            err "Could not remove backup directory."
            return 1
        fi

        ok "Backup directory cleaned up"

    elif [[ -d "$QS_DIR" ]]; then
        # The user kept the configuration, so a missing backup is unexpected.
        err "Backup directory is missing. Preserving backup record."
        return 1
    fi

    # Remove the record only after successful cleanup.
    rm -f -- "$BACKUP_RECORD"
}

get_caelestia_pids() {
    pgrep -u "$UID" -f \
        '(^|/)qs -c caelestia([[:space:]]|$)' || true
}

restart_caelestia() {
    local attempt
    local pids
    local pid

    [[ -n "${WAYLAND_DISPLAY:-}" ]] || {
        warn "No Wayland session detected. Restart Caelestia manually."
        return 0
    }

    if ! command -v pgrep >/dev/null 2>&1; then
        warn "pgrep is unavailable. Cannot safely verify shell shutdown."
        return 1
    fi

    if ! command -v caelestia >/dev/null 2>&1; then
        warn "Caelestia command not found."
        return 1
    fi

    info "Stopping existing Caelestia shell..."

    qs -c caelestia kill >/dev/null 2>&1 || true

    for ((attempt = 0; attempt < 25; attempt++)); do
        pids="$(get_caelestia_pids)"

        [[ -z "$pids" ]] && break

        sleep 0.2
    done

    # Fallback: send SIGTERM to remaining Caelestia instances.
    pids="$(get_caelestia_pids)"

    if [[ -n "$pids" ]]; then
        warn "Graceful shutdown did not finish. Sending SIGTERM..."

        while IFS= read -r pid; do
            [[ -n "$pid" ]] && kill -TERM "$pid" 2>/dev/null || true
        done <<< "$pids"

        for ((attempt = 0; attempt < 25; attempt++)); do
            pids="$(get_caelestia_pids)"

            [[ -z "$pids" ]] && break

            sleep 0.2
        done
    fi

    pids="$(get_caelestia_pids)"

    if [[ -n "$pids" ]]; then
        warn "Caelestia processes are still running:"
        printf '%s\n' "$pids"
        err "Refusing to launch another instance."
        return 1
    fi

    info "Starting Caelestia shell..."

    setsid caelestia shell -d >/dev/null 2>&1 < /dev/null &

    sleep 1

    pids="$(get_caelestia_pids)"

    if [[ -n "$pids" ]]; then
        ok "Caelestia restarted"
    else
        warn "Caelestia launch was requested, but no process was detected."
        warn "Check Quickshell logs for errors."
        return 1
    fi
}

main() {
    info "Starting Caelestia Desktop HUD removal..."

    remove_service

    if ! restore_backup; then
        err "Could not restore the backup. Existing backup data has been preserved."
        return 1
    fi

    if (( RESTORE_FAILED == 1 )); then
        err "Uninstallation incomplete. Fix restoration errors before retrying."
        return 1
    fi

    if [[ -n "$BACKUP_DIR" ]]; then
        remove_seeded_config

        if ! cleanup_backup; then
            err "Backup cleanup failed. Backup record preserved."
            return 1
        fi
    fi

    if (( CHANGED == 0 )); then
        ok "No HUD installation changes found."
        info "Nothing to uninstall. Caelestia was left untouched."
        return 0
    fi

    if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
        restart_caelestia ||
            warn "Uninstallation completed, but Caelestia needs attention."
    else
        warn "Restart Caelestia manually after entering your Wayland session."
    fi

    echo
    ok "Uninstallation completed!"
}

main "$@"
