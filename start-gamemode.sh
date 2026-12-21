#!/usr/bin/env bash
set -euo pipefail

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
if [ -f "$XDG_RUNTIME_DIR/gamescope-environment" ]; then
    set -a
    # shellcheck disable=SC1090
    source "$XDG_RUNTIME_DIR/gamescope-environment"
    set +a
fi

export DISPLAY="${DISPLAY:-:0}"
if [ -n "${GAMESCOPE_WAYLAND_DISPLAY:-}" ] && [ -S "$XDG_RUNTIME_DIR/$GAMESCOPE_WAYLAND_DISPLAY" ]; then
    export WAYLAND_DISPLAY="$GAMESCOPE_WAYLAND_DISPLAY"
fi

# Give Gamescope, PipeWire, and networking a moment to settle
sleep 3

# Avoid duplicate instance if Discord is already running
if pgrep -f "$HOME/\.local/share/discord/[d]iscord" >/dev/null 2>&1 || pgrep -x Discord >/dev/null 2>&1; then
    exit 0
fi

# Start minimized under XWayland for reliable Gamescope compatibility
exec "$HOME/.local/share/discord/discord" --start-minimized --ozone-platform=x11
