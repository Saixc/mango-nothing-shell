#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.config/mango-nothing-backup-$(date +%Y%m%d-%H%M%S)"

if command -v pacman >/dev/null 2>&1; then
    PKGS=(mangowm quickshell ttf-jetbrains-mono-nerd)
    MISSING=()
    for p in "${PKGS[@]}"; do
        pacman -Qi "$p" >/dev/null 2>&1 || MISSING+=("$p")
    done
    [ ${#MISSING[@]} -gt 0 ] && sudo pacman -S --needed --noconfirm "${MISSING[@]}" || true
fi

if [ -d "$HOME/.config/quickshell" ] || [ -d "$HOME/.config/mango" ]; then
    mkdir -p "$BACKUP_DIR"
    [ -d "$HOME/.config/quickshell" ] && cp -r "$HOME/.config/quickshell" "$BACKUP_DIR/quickshell"
    [ -d "$HOME/.config/mango" ] && cp -r "$HOME/.config/mango" "$BACKUP_DIR/mango"
fi

mkdir -p "$HOME/.config/quickshell" "$HOME/.config/mango" "$HOME/Pictures/Screenshots"
cp -r "$REPO_DIR/config/quickshell/." "$HOME/.config/quickshell/"
if [ -d "$HOME/.config/quickshell/scripts" ]; then
    chmod +x "$HOME/.config/quickshell/scripts/"* 2>/dev/null || true
fi
cp "$REPO_DIR/config/mango/config.conf" "$HOME/.config/mango/config.conf"

if pgrep -x mango >/dev/null 2>&1; then
    mmsg dispatch reload_config 2>/dev/null || true
fi
if pgrep -x quickshell >/dev/null 2>&1 || pgrep -x qs >/dev/null 2>&1; then
    pkill -x quickshell 2>/dev/null || pkill -x qs 2>/dev/null || true
    sleep 0.3
    setsid -f qs >/dev/null 2>&1
fi

echo "Done! 100% Native Mango Nothing Shell installed."
