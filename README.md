# Caelestia Desktop HUD

Borderless, Material You–synced desktop widgets, an iOS-style AI depth-effect clock, live synced lyrics, and animated companions for **[Caelestia Shell](https://github.com/caelestia-dots/shell)** (Quickshell + Hyprland).

![Caelestia Desktop HUD Demo](assets/demo.gif)

> **[▶ Watch full 1080p MP4 recording (with audio)](assets/demo.mp4)** · [Static screenshot](preview.jpg)

**▶ Latest recording, with sound** (*Remember When* by Wallows, live lyrics, Bongo Cat and a dancing mascot):

https://github.com/user-attachments/assets/a1d90cfd-1adc-41dc-a143-2d338a4672a3

**Already on Caelestia? It's one command:** `git clone https://github.com/atheon006/caelestia-desktop-hud && cd caelestia-desktop-hud && ./install.sh` ([details](#installation)). Your files are backed up first and `./uninstall.sh` puts everything back. Want to move things with the mouse instead of editing QML? See [Remix it with Tokimy](#remix-it-with-tokimy).

## Features

- **Material You Theme Sync** — Every widget uses Caelestia's  `Colours.palette` (`m3primary`, `m3onSurface`, `m3onSurfaceVariant`, `m3tertiaryContainer`) with smooth `CAnim` transitions whenever you change wallpapers.
- **Depth-Effect Clock (`DepthClock.qml`)**
  - Layers the wallpaper subject in front of the desktop clock using `rembg` (`birefnet-general` by default, or `u2net` / `isnet-anime` / `bria-rmbg`).
  - Smart placement algorithm (`depth_analyse.py`) positions the clock cleanly around the subject (`auto`, `random`, or `fixed`), with 5 clock styles (`ios`, `cyberpunk`, `minimal`, `kanji`, `neon`) and 5 sizes (`mini`, `compact`, `standard`, `large`, `huge`).
  - On-demand `systemd --user` preload service (`CPUQuota=60%`, `MemoryMax=3G`) — processes wallpaper changes only, bounds cutout generation to 2048 px per side, and limits retries after repeated failures.
- **Left Column Widgets (`x=110`, `width=380`)**
  - **Weather (`DesktopWeather.qml`)**: Current temp, feels-like, humidity & 4-day forecast via `wttr.in` (IP-based, 30-min refresh + offline cache) + Caelestia's session animated mascot (`kurukuru.gif`).
  - **Todo (`DesktopTodo.qml`)**: Plain-text checklist backed by `~/.config/desktop-todo.txt` (`x ` prefix marks completed items).
  - **Live Synced Lyrics (`DesktopLyrics.qml`)**: Connects directly to Caelestia's `Lyrics` service (LRCLIB / NetEase) and scrolls synced lyrics above the player.
  - **Now Playing (`DesktopNowPlaying.qml`)**: MPRIS integration (`Players.active`), round album art, clickable **Previous / Play-Pause / Next / Lyrics toggle** controls, beat-synced **Bongo Cat** when playing, plus **ShigurePls / konataPls** (from 7TV) dancing directly on the *EN LECTURE* underline and alternating randomly on track change or lyrics toggle.
- **Right Column Widgets (`rightMargin=50`)**
  - **Agenda (`DesktopAgenda.qml`)**: Plain-text schedule backed by `~/.config/desktop-agenda.txt` (`HH:MM|Title|Day`).
  - **System Monitor (`DesktopSystem.qml`)**: CPU, RAM, Disk, Temperature bars + network throughput (`↓ / ↑`) and uptime via `/proc`, `df`, and `sensors` (2s refresh).
  - **GitHub Activity (`GithubActivity.qml`)**: 16-week contribution heatmap, yearly total, longest streak, repos/stars/followers, and recent commits via `gh api graphql` with full offline cache (`~/.cache/caelestia/github_activity.json`).
- **Resource-saving mode** — One toggle hides the widgets and pauses everything they do: network fetches, system polling, lyrics, animated GIFs, the audio visualiser and the AI cutout service. The clock stays, without the depth effect. See [Resource-saving mode](#resource-saving-mode).
- **Theme-aware contrast gradients** — The left and right gradients that keep text readable now use Caelestia's `m3background` instead of a fixed color.

---

## Prerequisites

- Working **[Caelestia Shell](https://github.com/caelestia-dots/shell)** install at `~/.config/quickshell/caelestia`. A packaged, system-wide Caelestia works too: the installer copies it to your config folder first.
- `quickshell`, `python3`, `curl`
- **Recommended:**
  - `ttf-rubik` (or Rubik font installed)
  - `lm_sensors` (`sensors` command for CPU temperature)
  - `gh` ([GitHub CLI](https://cli.github.com/)) authenticated via `gh auth login` (for the GitHub widget)
  - `playerctl` / MPRIS-compatible music player (Feishin, Spotify, mpv-mpris, etc.)

---

## Installation

```bash
git clone https://github.com/atheon006/caelestia-desktop-hud.git
cd caelestia-desktop-hud
./install.sh
```

### Installer Options

```bash
# Use the lighter/faster u2net model instead of birefnet-general (~170 MB vs ~928 MB)
./install.sh --model u2net

# Install widgets only (skip Python rembg venv, AI model download, and depth service)
./install.sh --no-depth
```

`install.sh` automatically backs up your existing `~/.config/quickshell/caelestia/modules/background/` and `shell.json` before copying anything, so you can revert anytime with:

```bash
./uninstall.sh
```

---

## Resource-saving mode

Gaming, on battery, or just want a clean desktop? Switch the HUD to resource-saving mode:

```bash
~/.config/quickshell/caelestia/scripts/resource_mode.py toggle   # or: saving / normal
```

It writes `~/.local/state/caelestia/resource-saving` (the widgets react instantly) and stops or restarts the depth cutout service. Bind it to a key in `hyprland.conf`:

```ini
bind = SUPER SHIFT, E, exec, ~/.config/quickshell/caelestia/scripts/resource_mode.py toggle
```

**Optional bar button.** `extras/ResourceSaverButton.qml` is the eco button I use in my bar (it shows the current mode and toggles it). It isn't installed automatically because it means editing a Caelestia bar file: copy it to `~/.config/quickshell/caelestia/modules/bar/components/`, then add `ResourceSaverButton {}` where you want it, for example at the end of the layout in `modules/bar/components/Clock.qml`.

---

## Remix it with Tokimy

Want this layout but your way, without touching QML? **[Tokimy](https://github.com/elvisali029-boop/tokimy)** (desktop widgets for Hyprland, by Iro007, I contribute to it) detects this HUD and rebuilds it in one click:

- *Existing* → *Rebuild this desktop in Tokimy*: the same widgets, spots, colors, data, mascots and Bongo Cat, as normal Tokimy widgets.
- Then drag, resize, recolor or remove anything with the mouse, at any resolution, and click *Apply*.
- Add animated 7TV emotes from its interface, or use an animated wallpaper.
- Your Caelestia config is never changed. While Tokimy is open, it hides this HUD through the resource-saving mode above, so you never get two layers.
- Not on Caelestia? The **Caelestia HUD** theme in Tokimy's gallery gives you the same layout.

---

## Configuration & Customization

### Depth Clock (`~/.config/caelestia/shell.json`)

```json
{
  "background": {
    "wallpaperEnabled": true,
    "depthClock": {
      "enabled": true,
      "depthEffect": true,
      "mode": "auto",
      "style": "ios",
      "size": "mini",
      "model": "birefnet-general"
    }
  }
}
```

- `style`: `"ios"`, `"cyberpunk"`, `"minimal"`, `"kanji"`, `"neon"`
- `size`: `"mini"`, `"compact"`, `"standard"`, `"large"`, `"huge"`
- `mode`: `"auto"`, `"random"`, `"fixed"`
- `model`: `"birefnet-general"`, `"u2net"`, `"isnet-anime"`, `"isnet-general-use"`, `"bria-rmbg"`, `"silueta"`

### Todo & Agenda Files

- **`~/.config/desktop-todo.txt`** (one task per line; prefix `x ` to mark done):
  ```text
  x Done task example
  Pending task example
  ```
- **`~/.config/desktop-agenda.txt`** (`HH:MM|Title|Day`):
  ```text
  09:30|Morning Coffee & Focus|Today
  14:00|Code Review|Today
  19:00|Evening Walk|Tomorrow
  ```

### GitHub Activity Widget

No configuration needed — the widget automatically fetches **your own** GitHub activity based on whoever is authenticated with the GitHub CLI on your machine. Just run once:

```bash
gh auth login
```

> [!NOTE]
> If `gh` is not installed or not authenticated, the widget silently falls back to the last cached data (`~/.cache/caelestia/github_activity.json`). No crash, just stale data.

### Dancing Mascots & Language

- Mascot GIFs/WebPs live in `~/.config/quickshell/caelestia/assets/` (`shigurepls.webp`, `konatapls.gif`) and are listed in `danceMascot.mascots` inside `modules/background/Background.qml`. Drop more 7TV transparent `.webp`/`.gif` files there and add them to the array!
- Widget headers and weather strings currently default to French (`MÉTÉO`, `À FAIRE`, `EN LECTURE`, `lang=fr` in `DesktopWeather.qml`). You can easily edit the `title:` strings in `Desktop*.qml` and switch `lang=fr` to `lang=en` in `DesktopWeather.qml` if preferred.
- Widget positions in `Background.qml` are tuned for **1920×1080**; adjust `x` / `y` / `rightMargin` if you run a different resolution, or rebuild the HUD in [Tokimy](#remix-it-with-tokimy) and move things with the mouse.

---

## Tested on

| Component | Version |
|-----------|---------|
| **Distro** | CachyOS (Arch-based) |
| **Compositor** | Hyprland 0.57 |
| **Shell** | Caelestia Shell (Quickshell 0.3.2) |
| **Display** | 1920×1080 |
| **Qt** | 6.12.x |

> [!NOTE]
> Positions are tuned for **1920×1080**. If you run a different resolution, adjust `x` / `y` / `rightMargin` values in `modules/background/Background.qml`.

---

## Credits

- Built on top of **[Caelestia Shell](https://github.com/caelestia-dots/shell)**
- Depth cutout powered by **[rembg](https://github.com/danielgatis/rembg)**
- Dancing mascots from **[7TV](https://7tv.app/emotes)**:
  - [ShigurePls](https://7tv.app/emotes/01HBCFJVK0000ECTPKPBM88H60)
  - [konataPls](https://7tv.app/emotes/01FKX0KY6G0004X8QJ9S80KCRD)
