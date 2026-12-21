#!/usr/bin/env bash
set -euo pipefail

# Removes the SteamOS Native Discord fix installed by install.sh.
# Leaves ~/.config/discord (your login/settings) and Flatpak Discord intact.

if systemctl --user list-unit-files discord-gamemode.service >/dev/null 2>&1; then
  systemctl --user disable --now discord-gamemode.service 2>/dev/null || true
fi

rm -f "$HOME/.config/systemd/user/discord-gamemode.service"
rm -f "$HOME/.local/share/applications/discord.desktop"
rm -rf "$HOME/.local/share/discord"

systemctl --user daemon-reload
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi

echo "Removed native Discord launcher and Gaming Mode service."
echo "Note: ~/.config/discord and ~/.local/share/rpc-bridge (if installed) were kept."
echo "To remove them manually:"
echo "  rm -rf ~/.config/discord ~/.local/share/rpc-bridge"
