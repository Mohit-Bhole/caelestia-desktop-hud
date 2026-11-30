#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
QS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia"
CAELESTIA_CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia"
VENV_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/caelestia-rembg"
REMBG_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/rembg"
SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
BACKUP_RECORD="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia-desktop-hud-backup"
# Written when the installer had to copy a system-wide (e.g. pacman) config into
# $QS_DIR, so uninstall.sh knows it may offer to remove that copy again.
SEEDED_MARKER="$QS_DIR/.seeded-from-system"

INSTALL_DEPTH=1
AI_MODEL="birefnet-general"
AUTO_YES=0

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Install Caelestia Desktop HUD (depth-effect clock + Material You desktop widgets).

Options:
  --no-depth         Skip Python rembg venv, AI model download, and depth service
  --model <name>     AI segmentation model to pre-download (default: birefnet-general)
                     Alternatives: u2net (smaller/faster), isnet-anime, silueta
  -y, --yes          Non-interactive mode (assume yes to prompts)
  -h, --help         Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-depth) INSTALL_DEPTH=0; shift ;;
        --model) AI_MODEL="${2:?Missing model name}"; shift 2 ;;
        -y|--yes) AUTO_YES=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1"; usage; exit 1 ;;
    esac
done

info()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()    { printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m  !\033[0m %s\n' "$*"; }
err()   { printf '\033[1;31m  ✗\033[0m %s\n' "$*" >&2; }

# Look for a system-wide Caelestia Quickshell config (e.g. the pacman package
# installs to /etc/xdg/quickshell/caelestia). Prints the path, or returns 1.
find_system_qs_dir() {
    local -a dirs
    local d
    IFS=: read -ra dirs <<< "${XDG_CONFIG_DIRS:-/etc/xdg}"
    for d in "${dirs[@]}"; do
        [[ -n "$d" && -d "$d/quickshell/caelestia" ]] || continue
        printf '%s\n' "$d/quickshell/caelestia"
        return 0
    done
    return 1
}

# Copy a (possibly root-owned) config into the user's config dir as a real,
# writable directory. Quickshell prefers $XDG_CONFIG_HOME over XDG_CONFIG_DIRS,
# so this copy takes precedence over the packaged one.
seed_user_config() {
    local src="$1"
    [[ -L "$QS_DIR" ]] && rm -f -- "$QS_DIR"
    mkdir -p "$(dirname "$QS_DIR")"
    cp -rL -- "$src" "$QS_DIR"
    chmod -R u+w -- "$QS_DIR"
    touch "$SEEDED_MARKER"
    ok "Copied $src -> $QS_DIR"
}

# ---------------------------------------------------------------------------
# 1. Dependency checks. These run BEFORE anything on disk is created or
#    modified, so a failure here leaves the system untouched (nothing seeded,
#    nothing for uninstall.sh to roll back).
# ---------------------------------------------------------------------------
info "Checking dependencies..."
missing_req=()
for cmd in python3 curl qs; do
    command -v "$cmd" >/dev/null 2>&1 || missing_req+=("$cmd")
done
if (( ${#missing_req[@]} > 0 )); then
    err "Missing required commands: ${missing_req[*]}"
    exit 1
fi

command -v sensors >/dev/null 2>&1 || warn "'sensors' (lm_sensors) not found — CPU temp widget will read sysfs/fallback."
command -v gh >/dev/null 2>&1 || warn "'gh' (GitHub CLI) not found — GitHub widget needs 'gh auth login' to fetch your stats."
if command -v fc-list >/dev/null 2>&1; then
    fc-list : family | grep -qi "Rubik" || warn "Font 'Rubik' not found — install ttf-rubik (or google-fonts) for exact typography."
fi

# ---------------------------------------------------------------------------
# 2. Locate (and, if needed, seed) the Caelestia Quickshell config.
# ---------------------------------------------------------------------------

# A symlink into a root-owned location (e.g. ~/.config/quickshell/caelestia ->
# /etc/xdg/quickshell/caelestia) passes the checks below, but every write after
# that would hit a read-only directory. Replace it with a real copy.
if [[ -L "$QS_DIR" ]]; then
    link_target="$(readlink -f -- "$QS_DIR" || true)"
    if [[ -n "$link_target" && -d "$link_target" && ! -w "$link_target" ]]; then
        warn "$QS_DIR is a symlink to read-only $link_target"
        warn "Replacing the symlink with a writable copy."
        seed_user_config "$link_target"
    fi
fi

if [[ ! -d "$QS_DIR" ]]; then
    if sys_dir="$(find_system_qs_dir)"; then
        warn "No user-level config at $QS_DIR; found system-wide Caelestia at $sys_dir"
        warn "Copying it so it can be modified without root."
        warn "The copy takes precedence over the package, so caelestia-shell updates won't apply until it is removed (./uninstall.sh offers to do this)."
        seed_user_config "$sys_dir"
    else
        err "Caelestia Quickshell config not found at: $QS_DIR"
        err "(also searched XDG_CONFIG_DIRS: ${XDG_CONFIG_DIRS:-/etc/xdg})"
        echo "Please install Caelestia shell first: https://github.com/caelestia-dots/shell"
        exit 1
    fi
fi

if [[ ! -w "$QS_DIR" ]]; then
    err "$QS_DIR is not writable by the current user."
    exit 1
fi

# Backup existing files before modifying
TS="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$QS_DIR/.backup-desktop-hud-$TS"
info "Backing up existing files to $BACKUP_DIR..."
mkdir -p "$BACKUP_DIR/modules/background" "$BACKUP_DIR/scripts" "$(dirname "$BACKUP_RECORD")"

for f in "$REPO_DIR"/modules/background/*.qml; do
    base="$(basename "$f")"
    if [[ -f "$QS_DIR/modules/background/$base" ]]; then
        cp -a "$QS_DIR/modules/background/$base" "$BACKUP_DIR/modules/background/$base"
    fi
done
for f in "$REPO_DIR"/scripts/*.py; do
    base="$(basename "$f")"
    if [[ -f "$QS_DIR/scripts/$base" ]]; then
        cp -a "$QS_DIR/scripts/$base" "$BACKUP_DIR/scripts/$base"
    fi
done
[[ -f "$CAELESTIA_CFG_DIR/shell.json" ]] && cp -a "$CAELESTIA_CFG_DIR/shell.json" "$BACKUP_DIR/caelestia-shell.json"
[[ -f "$QS_DIR/shell.json" ]] && cp -a "$QS_DIR/shell.json" "$BACKUP_DIR/qs-shell.json"
echo "$BACKUP_DIR" > "$BACKUP_RECORD"
ok "Backup saved"

info "Installing QML modules, Python scripts, and mascot assets..."
mkdir -p "$QS_DIR/modules/background" "$QS_DIR/scripts" "$QS_DIR/assets"
cp -f "$REPO_DIR"/modules/background/*.qml "$QS_DIR/modules/background/"
cp -f "$REPO_DIR"/scripts/*.py "$QS_DIR/scripts/"
chmod +x "$QS_DIR"/scripts/*.py
cp -f "$REPO_DIR"/assets/shigurepls.webp "$REPO_DIR"/assets/konatapls.gif "$QS_DIR/assets/"
ok "Overlay files installed into $QS_DIR"

mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}"
if [[ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-todo.txt" ]]; then
    cp "$REPO_DIR/examples/desktop-todo.txt" "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-todo.txt"
    ok "Created sample ~/.config/desktop-todo.txt"
fi
if [[ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-agenda.txt" ]]; then
    cp "$REPO_DIR/examples/desktop-agenda.txt" "${XDG_CONFIG_HOME:-$HOME/.config}/desktop-agenda.txt"
    ok "Created sample ~/.config/desktop-agenda.txt"
fi

info "Updating Caelestia shell configuration..."
merge_json() {
    local target="$1"
    local model="$2"
    local depth_enabled="$3"
    mkdir -p "$(dirname "$target")"
    python3 - "$target" "$model" "$depth_enabled" <<'PY'
import json, os, sys

path, model, depth_flag = sys.argv[1], sys.argv[2], (sys.argv[3] == "1")
data = {}
if os.path.isfile(path):
    try:
        with open(path, "r") as f:
            data = json.load(f)
    except Exception:
        data = {}

bg = data.setdefault("background", {})
bg.setdefault("wallpaperEnabled", True)
bg.setdefault("desktopClock", {})["enabled"] = False
dc = bg.setdefault("depthClock", {})
dc.setdefault("enabled", True)
dc["depthEffect"] = depth_flag
dc.setdefault("mode", "auto")
dc.setdefault("style", "ios")
dc.setdefault("size", "mini")
dc["model"] = model

tmp = path + ".tmp"
with open(tmp, "w") as f:
    json.dump(data, f, indent=4)
    f.write("\n")
os.replace(tmp, path)
PY
}

merge_json "$CAELESTIA_CFG_DIR/shell.json" "$AI_MODEL" "$INSTALL_DEPTH"
merge_json "$QS_DIR/shell.json" "$AI_MODEL" "$INSTALL_DEPTH"
ok "Merged depthClock settings into shell.json"

if (( INSTALL_DEPTH == 1 )); then
    info "Setting up isolated Python environment for Depth Clock ($VENV_DIR)..."
    if [[ ! -x "$VENV_DIR/bin/python3" ]]; then
        python3 -m venv "$VENV_DIR"
    fi
    "$VENV_DIR/bin/pip" install --upgrade pip >/dev/null
    "$VENV_DIR/bin/pip" install "rembg[cpu]" onnxruntime pillow numpy scipy
    ok "Python rembg environment ready"

    info "Pre-downloading AI segmentation model '$AI_MODEL' (first time may take a few minutes)..."
    mkdir -p "$REMBG_HOME"
    REMBG_HOME="$REMBG_HOME" "$VENV_DIR/bin/python3" -c "from rembg import new_session; new_session('$AI_MODEL')"
    ok "Model '$AI_MODEL' ready in $REMBG_HOME"

    info "Installing systemd user service for on-demand wallpaper cutout generation..."
    mkdir -p "$SYSTEMD_USER_DIR"
    cp -f "$REPO_DIR/systemd/caelestia-depth-preload.service" "$SYSTEMD_USER_DIR/caelestia-depth-preload.service"
    if command -v systemctl >/dev/null 2>&1; then
        systemctl --user daemon-reload
        systemctl --user enable --now caelestia-depth-preload.service
        ok "Service caelestia-depth-preload.service enabled & started"
    else
        warn "systemctl not found — start $QS_DIR/scripts/depth_preload.py manually."
    fi
else
    warn "Skipping depth cutout venv & service (--no-depth)."
fi

mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia"
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    info "Fetching initial GitHub activity cache..."
    python3 "$QS_DIR/scripts/github_activity.py" || warn "GitHub cache fetch failed (will retry on schedule)"
fi

if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    info "Restarting Caelestia shell..."
    qs -c caelestia kill >/dev/null 2>&1 || true
    sleep 0.5
    setsid caelestia shell -d >/dev/null 2>&1 < /dev/null &
    ok "Caelestia restarted"
else
    warn "No WAYLAND_DISPLAY detected in this shell — restart Caelestia manually with: caelestia shell -d"
fi

echo
ok "Installation complete!"
echo "   • Todo list : ~/.config/desktop-todo.txt"
echo "   • Agenda    : ~/.config/desktop-agenda.txt"
echo "   • Clock cfg : ~/.config/caelestia/shell.json (style, size, model)"
echo "   • Restore   : ./uninstall.sh"
