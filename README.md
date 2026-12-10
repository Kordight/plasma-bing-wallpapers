# Plasma Bing Wallpapers

A native **KDE Plasma 6** dynamic Bing wallpaper suite with **3-layer deduplication**, multi-monitor orientation awareness, a built-in **Plasma Wallpaper Plugin**, and a **System Tray / Panel Companion Applet**.

## Features

- **Zero Image Duplication (3-Layer Guarantee)**
  1. **Cross-Market Canonical ID Normalization:** Recognizes that `OHR.CheshireDeer_ROW9157355390` (`pl-PL`) and `OHR.CheshireDeer_JA-JP8082534450` (`ja-JP`) are the same photograph and never downloads or assigns duplicates across regions.
  2. **Content-Addressed Cache + SHA-256 Deduplication:** Stores images once under `~/.local/share/bing-wallpapers/images/<CanonicalId>_<Variant>.jpg` and verifies SHA-256 hashes before saving—eliminating redundant downloads and duplicate files on disk.
  3. **Cross-Monitor & Lock Screen Uniqueness:** Queries every active Plasma screen and guarantees strictly distinct images across all monitors and the lock screen.
- **Orientation-Aware Multi-Monitor Support**
  - Detects exact screen count and rotated geometry via Plasma's `screenGeometry()` API.
  - Serves native **1080×1920 portrait** Bing crops on vertical monitors (configurable) and **4K UHD** images on landscape monitors.
- **Native KDE Plasma 6 Integration**
  - **Plasma Wallpaper Plugin (`Plasma/Wallpaper`):** Appears natively in *Right-click Desktop → Desktop and Wallpaper → Wallpaper Type → Bing Dynamic Wallpapers* with Breeze/Kirigami settings, smooth crossfade transitions, automatic Plasma accent color updates, and desktop right-click actions (*Refresh*, *Shuffle*, *Swap Monitors*, *Open Image*, *About This Image*).
  - **Companion Applet (`Plasma/Applet`):** Works in any Plasma Panel or directly inside the **System Tray** (`SystemServices`), showing live thumbnail cards for every monitor + lock screen, metadata, cache stats, pause/resume, shuffle, and swap controls.
  - **Bilingual UI (EN / PL):** Automatically adapts to your Plasma locale.
- **Reliable Scheduling & Modern Login Manager Support**
  - `systemd --user` timer runs after login (`OnStartupSec=45s` with network-readiness retries), twice daily (`00:15` & `12:15`), and with `Persistent=true` to catch missed runs after sleep.
  - Supports **Plasma Login Manager** (`plasma-login-manager`, Plasma 6.6+) as well as legacy **SDDM**.

## Architecture

```
plasma-bing-wallpapers/
├── bin/bing-wallpapers                                 # Python 3 stdlib CLI & deduplication engine
├── plasma/
│   ├── wallpaper/io.github.kordight.bingwallpapers/    # Native KDE Plasma 6 Wallpaper Plugin
│   └── applet/io.github.kordight.bingwallpapers/       # Native KDE Plasma 6 Panel/Tray Applet
├── systemd/
│   ├── bing-wallpapers.service                         # User oneshot service
│   └── bing-wallpapers.timer                           # Startup + daily persistent timer
├── tests/test_bing_wallpapers.py                       # Unit test suite
├── install.sh                                          # One-step installer & cache migration
└── uninstall.sh                                        # Clean uninstaller
```

## Requirements

- KDE Plasma 6 (`qdbus-qt6`, `kwriteconfig6`, `kpackagetool6`)
- Python 3.10+ (standard library only — zero pip dependencies)
- `systemd` user session

## Installation

```bash
git clone https://github.com/Kordight/plasma-bing-wallpapers.git
cd plasma-bing-wallpapers
./install.sh
```

The installer:
1. Installs `bing-wallpapers` into `~/.local/bin/bing-wallpapers`
2. Installs the native Plasma Wallpaper Plugin and Companion Applet via `kpackagetool6`
3. Installs and enables `bing-wallpapers.timer` in `~/.config/systemd/user/`
4. Runs an initial update that deduplicates and cleans up legacy cached files

### Adding the Companion Applet to System Tray or Panel
- **System Tray:** Right-click the System Tray arrow → *Configure System Tray…* → *Entries* → set **Bing Wallpapers** to *Always shown* or *Shown when relevant*.
- **Panel / Desktop:** *Enter Edit Mode* → *Add Widgets* → search **Bing Wallpapers**.

## CLI Usage

```bash
bing-wallpapers update             # Daily update (respects pause state)
bing-wallpapers update --force     # Force immediate refresh
bing-wallpapers shuffle            # Pick fresh non-duplicate wallpapers from recent pool
bing-wallpapers swap               # Swap wallpapers across connected monitors
bing-wallpapers status             # Human-readable status & cache statistics
bing-wallpapers status --json      # Machine-readable JSON status
bing-wallpapers pause / resume     # Pause or resume scheduled automatic updates
bing-wallpapers cleanup            # Deduplicate and prune expired unused cache files
bing-wallpapers config             # Show configuration
bing-wallpapers config --set desktop_market=en-US --set portrait_mode=auto
```

### Optional: Login Screen Wallpaper (Root)
Updates `plasma-login-manager` (`/etc/plasmalogin.conf`) automatically, or falls back to legacy SDDM:

```bash
sudo ~/.local/bin/bing-wallpapers --login-screen /path/to/image.jpg
```

## Running Tests

```bash
python3 -m unittest discover -s tests -v
```

## Uninstall

```bash
./uninstall.sh          # Keep cached wallpapers & config
./uninstall.sh --purge  # Remove everything including cache & config
```

## License

GPL-3.0-or-later
