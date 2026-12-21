#!/usr/bin/env bash
set -euo pipefail

# Native Discord setup for Steam Deck (SteamOS)
# - Installs the official native Linux Discord tarball into ~/.local/share/discord
# - Optionally migrates your existing Flatpak Discord profile to ~/.config/discord
#   (strips Flatpak-only update flags; leaves the Flatpak itself untouched as backup)
# - Removes the Flatpak discord-rpc.conf tmpfiles symlink so Discord creates a real socket
# - Installs a user systemd service bound to gamescope-session.target so Discord runs
#   minimized in the background in Gaming Mode and exits cleanly in Desktop Mode
# - Optional (--with-rpc-bridge): downloads EnderIce2/rpc-bridge for Proton games with
#   in-game Discord Rich Presence

DISCORD_DIR="$HOME/.local/share/discord"
DISCORD_CFG="$HOME/.config/discord"
FLATPAK_CFG="$HOME/.var/app/com.discordapp.Discord/config/discord"
DESKTOP_FILE="$HOME/.local/share/applications/discord.desktop"
SYSTEMD_USER_DIR="$HOME/.config/systemd/user"
SERVICE_FILE="$SYSTEMD_USER_DIR/discord-gamemode.service"
RPC_BRIDGE_DIR="$HOME/.local/share/rpc-bridge"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

WITH_RPC_BRIDGE=0
SKIP_MIGRATE=0

for arg in "$@"; do
  case "$arg" in
    --with-rpc-bridge) WITH_RPC_BRIDGE=1 ;;
    --skip-migrate) SKIP_MIGRATE=1 ;;
    -h|--help)
      echo "Usage: $0 [--with-rpc-bridge] [--skip-migrate]"
      echo "  --with-rpc-bridge  Also install EnderIce2/rpc-bridge for Proton native RPC"
      echo "  --skip-migrate     Do not copy existing Flatpak Discord profile"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

echo "[1/6] Installing official native Linux Discord into $DISCORD_DIR ..."
mkdir -p "$DISCORD_DIR"
TMP_TAR="$(mktemp /tmp/discord-native-XXXXXX.tar.gz)"
trap 'rm -f "$TMP_TAR"' EXIT
curl -fsSL -o "$TMP_TAR" "https://discord.com/api/download?platform=linux&format=tar.gz"
tar -xzf "$TMP_TAR" -C "$DISCORD_DIR" --strip-components=1
chmod +x "$DISCORD_DIR/discord" "$DISCORD_DIR/updater_bootstrap"

echo "[2/6] Installing Gaming Mode wrapper script ..."
cp -f "$SCRIPT_DIR/start-gamemode.sh" "$DISCORD_DIR/start-gamemode.sh"
chmod +x "$DISCORD_DIR/start-gamemode.sh"

echo "[3/6] Removing Flatpak IPC symlink override (if present) ..."
if [ -f "$HOME/.config/user-tmpfiles.d/discord-rpc.conf" ]; then
  if grep -q 'com.discordapp.Discord/discord-ipc-0' "$HOME/.config/user-tmpfiles.d/discord-rpc.conf" 2>/dev/null; then
    rm -f "$HOME/.config/user-tmpfiles.d/discord-rpc.conf"
  fi
fi
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
if [ -L "$RUNTIME_DIR/discord-ipc-0" ]; then
  rm -f "$RUNTIME_DIR/discord-ipc-0"
fi

echo "[4/6] Checking Discord profile migration ..."
if [ "$SKIP_MIGRATE" -eq 0 ] && [ -d "$FLATPAK_CFG" ] && [ ! -d "$DISCORD_CFG" ]; then
  if pgrep -x Discord >/dev/null 2>&1; then
    echo "Please close Discord before running the migration (or re-run with --skip-migrate)." >&2
    exit 1
  fi
  echo "  Copying Flatpak profile -> $DISCORD_CFG (Flatpak remains intact as backup) ..."
  mkdir -p "$DISCORD_CFG"
  cp -a "$FLATPAK_CFG/." "$DISCORD_CFG/"
  rm -rf \
    "$DISCORD_CFG"/1.0.* \
    "$DISCORD_CFG/Cache" \
    "$DISCORD_CFG/GPUCache" \
    "$DISCORD_CFG/Code Cache" \
    "$DISCORD_CFG/logs" \
    "$DISCORD_CFG"/Singleton* \
    "$DISCORD_CFG/discord_asset_cache"

  python3 - "$DISCORD_CFG/settings.json" <<'PY'
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
data = json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}
data.pop("SKIP_HOST_UPDATE", None)
data.pop("SKIP_MODULE_UPDATE", None)
data.setdefault("MINIMIZE_TO_TRAY", True)
p.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
PY
else
  echo "  Skipping profile migration (already exists, missing Flatpak config, or --skip-migrate)."
fi

echo "[5/6] Creating desktop entry and systemd user service for Gaming Mode ..."
mkdir -p "$(dirname "$DESKTOP_FILE")"
cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Name=Discord (Native)
StartupWMClass=discord
Comment=Official native Discord without Flatpak PID sandbox (real game detection and activity history)
GenericName=Internet Messenger
Exec=$DISCORD_DIR/discord --url -- %u
Icon=$DISCORD_DIR/discord.png
Type=Application
Categories=Network;InstantMessaging;
MimeType=x-scheme-handler/discord;
Path=$DISCORD_DIR
EOF
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$(dirname "$DESKTOP_FILE")" >/dev/null 2>&1 || true
fi

mkdir -p "$SYSTEMD_USER_DIR"
cp -f "$SCRIPT_DIR/systemd/discord-gamemode.service" "$SERVICE_FILE"
systemctl --user daemon-reload
systemctl --user enable discord-gamemode.service

if [ "$WITH_RPC_BRIDGE" -eq 1 ]; then
  echo "[6/6] Installing EnderIce2/rpc-bridge into $RPC_BRIDGE_DIR ..."
  mkdir -p "$RPC_BRIDGE_DIR"
  BRIDGE_URL="$(python3 - <<'PY'
import json, urllib.request
req = urllib.request.Request(
    "https://api.github.com/repos/EnderIce2/rpc-bridge/releases/latest",
    headers={"User-Agent": "steamdeck-discord-native-fix"},
)
with urllib.request.urlopen(req, timeout=20) as r:
    rel = json.load(r)
for asset in rel.get("assets", []):
    if asset.get("name") == "bridge.zip":
        print(asset["browser_download_url"])
        break
PY
)"
  if [ -z "$BRIDGE_URL" ]; then
    echo "Could not find bridge.zip in latest EnderIce2/rpc-bridge release." >&2
    exit 1
  fi
  curl -fsSL -o "$RPC_BRIDGE_DIR/bridge.zip" "$BRIDGE_URL"
  python3 - "$RPC_BRIDGE_DIR/bridge.zip" "$RPC_BRIDGE_DIR" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    z.extractall(sys.argv[2])
PY
  chmod +x "$RPC_BRIDGE_DIR/bridge.sh" "$RPC_BRIDGE_DIR/bridge.exe"
  echo "  For Proton games with in-game Discord RPC, set Steam launch option:"
  echo "    $RPC_BRIDGE_DIR/bridge.sh %command%"
else
  echo "[6/6] Skipping rpc-bridge (pass --with-rpc-bridge to install it)."
fi

echo ""
echo "Done! Next steps:"
echo "  1. Launch 'Discord (Native)' once in Desktop Mode so it downloads its modules."
echo "  2. In Discord: Settings -> Activity Privacy -> enable sharing detected activity."
echo "  3. Do NOT run Flatpak Discord and Native Discord at the same time."
echo "  4. Switch to Gaming Mode; discord-gamemode.service will auto-start it minimized."
