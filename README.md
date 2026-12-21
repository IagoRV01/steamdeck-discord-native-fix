# Steam Deck Native Discord Fix

Fix **real** Discord game detection, **Recent Activity**, **playtime tracking**, and **Gaming Mode background operation** on SteamOS / Steam Deck.

> **Resumen en español:** Este script reemplaza el uso de Discord Flatpak (cuyo sandbox aísla `/proc` e impide que Discord detecte juegos reales, sume horas o guarde *Actividad reciente*) por **Discord nativo oficial** instalado en `~/.local/share/discord` (sobrevive a actualizaciones de SteamOS), migra tu sesión existente sin borrar el Flatpak, y añade un servicio `systemd` de usuario enganchado a `gamescope-session.target` para que Discord arranque automáticamente minimizado en **Modo Gaming**. Opcionalmente instala `EnderIce2/rpc-bridge` para juegos de Proton con Rich Presence nativo dentro del juego.

---

## Why Flatpak Discord & External RPC Daemons Fall Short

1. **Flatpak PID sandboxing:** Flatpak isolates `/proc` (`--unshare-pid`). Discord's built-in game detector (`RunningGameStore`) cannot see host processes, so it never records real playtime or *Recent Activity*.
2. **External `SET_ACTIVITY` RPC isn't the same as native detection:** Daemons or plugins that push `SET_ACTIVITY` over IPC only show a live *"Playing..."* banner while open. Discord does **not** count them the same way for *Recent Activity* history / hours after you close the game.
3. **Gaming Mode:** Flatpak Discord isn't running in the background in SteamOS Gaming Mode unless launched manually as a non-Steam app.

## What This Fix Does

1. **Installs official native Linux Discord** (tarball bootstrapper from Discord) into `~/.local/share/discord` — writable, auto-updating, and persistent across SteamOS immutable OS updates (no root required).
2. **Migrates your existing Flatpak Discord profile** (`~/.var/app/com.discordapp.Discord/config/discord` → `~/.config/discord`), stripping Flatpak-only flags (`SKIP_HOST_UPDATE`, `SKIP_MODULE_UPDATE`) and stale caches. Your Flatpak installation stays untouched as a backup.
3. **Restores the standard IPC socket** (`/run/user/$UID/discord-ipc-0`) by removing any old Flatpak `user-tmpfiles.d/discord-rpc.conf` symlink override.
4. **Enables automatic background Discord in Gaming Mode** via a user systemd unit (`discord-gamemode.service`) bound to **`gamescope-session.target`** (not a stale `gamescope-*` socket path, since SteamOS can leave `/run/user/1000/gamescope-0` behind in Desktop Mode). Discord starts minimized on XWayland (`:0`) when entering Gaming Mode and exits cleanly when returning to Desktop Mode.
5. **Optional `--with-rpc-bridge`:** Installs the latest [EnderIce2/rpc-bridge](https://github.com/EnderIce2/rpc-bridge) into `~/.local/share/rpc-bridge` so Windows games running under Proton that have built-in Discord RPC (lobbies, maps, invites) can talk to Linux Discord.

---

## Install

Switch to **Desktop Mode**, close Discord, and run:

```bash
git clone https://github.com/IagoRV01/steamdeck-discord-native-fix.git
cd steamdeck-discord-native-fix
chmod +x install.sh start-gamemode.sh uninstall.sh
./install.sh
```

To also install `EnderIce2/rpc-bridge` for Proton games with native in-game Discord RPC:

```bash
./install.sh --with-rpc-bridge
```

Then:
1. Open **Discord (Native)** once in Desktop Mode so it downloads its desktop modules and verifies your session.
2. In Discord: **Settings → Activity Privacy** → make sure sharing detected activity is enabled.
3. Do **not** run Flatpak Discord and Native Discord at the same time.
4. Switch back to **Gaming Mode** — `discord-gamemode.service` will start Discord automatically in the background.

### Optional: Proton In-Game Rich Presence (`rpc-bridge`)

If you used `--with-rpc-bridge`, add this to the Steam **Launch Options** of any Proton game that has built-in Discord RPC:

```bash
~/.local/share/rpc-bridge/bridge.sh %command%
```

*(Make sure to use the absolute path `/home/deck/.local/share/rpc-bridge/bridge.sh %command%` in Steam if `~` is not expanded.)*

---

## Flags

| Flag | Description |
| :--- | :--- |
| `--with-rpc-bridge` | Download and install latest `EnderIce2/rpc-bridge` into `~/.local/share/rpc-bridge` |
| `--skip-migrate` | Do not copy existing Flatpak Discord profile to `~/.config/discord` |

---

## Honest Notes & Caveats

- **Proton `.exe` matching:** Native Discord can see all host processes, so native Linux games and many Proton games are detected into *Registered Games* / *Recent Activity* like on Windows. However, some Windows games under Proton don't match Discord's executable rules automatically — for those, add the running game once in **Discord → Settings → Registered Games**.
- **Desktop Mode:** The `discord-gamemode.service` only runs under `gamescope-session.target` (Gaming Mode). In Desktop Mode, launch **Discord (Native)** normally from the application menu.
- **No root / read-only filesystem changes:** Everything installs under `$HOME/.local` and `$HOME/.config`, so SteamOS updates won't wipe it.

---

## Troubleshooting

```bash
# Check Gaming Mode service status and logs
systemctl --user status discord-gamemode.service
journalctl --user -u discord-gamemode.service -n 50 --no-pager

# Confirm Discord is creating a real Unix socket (not a Flatpak symlink)
ls -la /run/user/$(id -u)/discord-ipc-0
```

## Uninstall

```bash
./uninstall.sh
```

This removes `~/.local/share/discord`, `~/.local/share/applications/discord.desktop`, and `discord-gamemode.service` while leaving `~/.config/discord` and your Flatpak Discord intact.

## License

MIT — see [LICENSE](LICENSE).
