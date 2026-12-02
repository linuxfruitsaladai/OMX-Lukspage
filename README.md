<p align="center">
  <img src="assets/lukspage-banner.png" alt="OMX-Lukspage pixel-art banner" width="100%" />
</p>

<h1 align="center">🥗🔐 OMX-Lukspage</h1>

<p align="center">
  <b>Because the first password you type at boot shouldn't stare back at you from a static screen.</b><br />
  <sub>An animated Bayer-dithered LUKS disk-unlock boot splash &amp; companion plugin (<code>linuxfruitsaladai.omx-lukspage</code>) for <a href="https://omarchy.org/">Omarchy</a>, matching <a href="https://github.com/linuxfruitsaladai/OMX-LockScreen-LFS">OMX-LockScreen-LFS</a> — freshly tossed by <b>LinuxFruitSalad-HAZK</b>.</sub>
</p>

---

### 🧪 What's Inside (`cat ~/.config/omx-luks.toml`)

```toml
[recipe]
vibe      = "OMX-LockScreen-LFS / omarchy.org HeroPixelField + etched OMARCHY wordmark"
layout    = "Dead-center OMARCHY (50% X, 50% Y) + 381x67 LUKS password box stacked below"
diet      = "1px-per-cell Canvas + run-length fillRect tuned for initramfs software rendering"
unlock    = ["cryptsetup LUKS via omarchy-splash", "Tab / Alt+F8 reveal", "Shift+Tab layout switch", "Esc console fallback"]
themes    = "All 22 Omarchy stock palettes + dynamic fallback from /run/omarchy-splash/colors"
```

---

## Showcase

### 1. Boot-In Reveal & `OMARCHY` Wordmark Etch
Staggered Bayer reveal across the pixel field inside the initramfs while the `OMARCHY` wordmark etches in (`laseretch`) and settles into the 5-tone gradient logo above the centered LUKS disk password prompt.

![Boot-in reveal and wordmark etch animation](assets/demo-etch-reveal.gif)

<table>
  <tr>
    <td align="center" width="50%">
      <img src="assets/demo-interactive.gif" alt="Interactive pointer glow, typing pulses, password reveal, progress bar, and wrong-password shockwave" width="100%" />
      <br />
      <sub><b>2. Pointer Glow, Typing Pulses, Reveal &amp; Wrong-Password Shockwave</b></sub>
    </td>
    <td align="center" width="50%">
      <img src="assets/demo-themes.gif" alt="Live Omarchy theme palette synchronization from ESP credentials" width="100%" />
      <br />
      <sub><b>3. Live Sync Across 22+ Omarchy Themes</b></sub>
    </td>
  </tr>
</table>

---

## How It Works

### 1. Pixel Field Engine (`ui/PixelField.qml` & `ui/PixelFieldModel.js`)
Ported from [OMX-LockScreen-LFS](https://github.com/linuxfruitsaladai/OMX-LockScreen-LFS) and `omarchy.org`'s `HeroPixelField` to run standalone in the initramfs without desktop shell dependencies:
- **Noise & Dithering**:
  - Generates a wraparound `128×128` smoothed value-noise grid (`VALUE_SEED = 10407530`, 2 passes of 3×3 box blur) and a `4096`-entry hash noise array (`HASH_SEED = 663316`).
  - Samples two counter-drifting octaves modulated by a radial vignette and a cubic quiet-zone around the password box / progress bar, quantized against `0.78 * bayer8x8 + 0.22 * hashNoise`.
- **Dual Orbs & 15×15 Pixel Ripples**:
  - Two out-of-phase Lissajous ambient orbs plus pointer glow illuminate nearby background cells and wordmark pixels.
  - Keystrokes, pointer click-and-release, and wrong LUKS passphrases spawn expanding `15×15` pixel ring ripples (`RIPPLE_RING`) — including a red error shockwave + horizontal shake animation on failed unlock.
- **Wordmark Etch Renderer (`wordmarkCanvas`)**:
  - Dedicated overlay canvas sized strictly to the `81×19` `OMARCHY` wordmark, supporting `laseretch`, `beams`, `decrypt`, `middleout`, and `sweep` animations, diagonal shimmer sweeps, crest twinkle, and click-to-etch.

### 2. Initramfs Software Rendering Optimizations
In early boot there is no Mesa/GPU userspace in the initramfs — `omarchy-splash` runs Sway (`WLR_RENDERER=pixman`) + Quickshell (`QT_QUICK_BACKEND=software`):
- **`1px`-per-cell background `Canvas` + nearest-neighbor `Scale` transform**: Rasterizes only `gridCols × gridRows` (`~175×100` px) and scales cleanly.
- **Horizontal run-length batching & zero-GC ticks**: Adjacent cells sharing a palette tone merge into one `ctx.fillRect(...)`, backed by precomputed `Float32Array`/`Uint8Array` buffers and a `256`-entry `SIN_LUT`.

### 3. Verified Immutable Bundle & `omarchy-splash` Overlay
- **Zero edits to `/usr/share/omarchy/`**: Instead of patching packaged Omarchy files (which `omarchy update` overwrites), `install.sh` enters a single root boundary, stages only the explicit allowlisted `ui/*` and `hook/*` payload files (rejecting symlinks) into a `0700` `root:root` directory under `/run`, and **verifies every byte against `SHA256SUMS` and the pinned reviewed manifest** before installation.
- **Immutable Root Bundle**: The verified payload is atomically installed as a read-only (`0555`/`0444`) `root:root` bundle at `/usr/local/share/omx-lukspage/`, and `/etc/initcpio/install/omx-lukspage` re-verifies `/usr/local/share/omx-lukspage/SHA256SUMS` and `root` ownership on every `mkinitcpio` / `omarchy-update-boot-splash` build before overlaying files onto `/usr/lib/omarchy-splash/ui/` inside the initramfs.
- **Automatic Theme Sync**: Reads `/run/omarchy-splash/colors` (injected at boot from the ESP credential updated by `omarchy theme set`), matching `(background|accent)` signatures against all 22 stock `THEME_PALETTES` and computing a harmonious 6-tone palette for custom themes.
- **Full Protocol Compatibility**: Preserves `/run/omarchy-splash/{request,answer,ready,dismissed,message,colors}`, `Esc` console fallback, `Shift+Tab` layout switching, and `splash.progress` IPC for seamless handoff to `startup-cover.qml`.

---

## Requirements

- **Omarchy with `omarchy-splash`** active in `mkinitcpio` `HOOKS` (standard on encrypted x86 Omarchy installs; systems using systemd-initramfs + Plymouth such as Apple Silicon are not supported).
- **Packages** (included with Omarchy's boot splash): `quickshell`, `sway`, `seatd`, `noto-fonts` (`/usr/share/fonts/noto/NotoSansMono-Regular.ttf`), `mkinitcpio`, and `omarchy-update-boot-splash`.
- **`sudo` privileges** when running `./install.sh` or `./uninstall.sh` (to write `/etc/initcpio/install/omx-lukspage`, `/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf`, `/usr/local/share/omx-lukspage/`, and rebuild boot images).

---

## File Overview

| File | Purpose |
| --- | --- |
| `manifest.json` | Omarchy plugin manifest (`linuxfruitsaladai.omx-lukspage`) |
| `Service.qml` | Optional Omarchy shell service exposing `omarchy-shell lukspage status\|preview` |
| `ui/shell.qml` | Initramfs Quickshell root (`omarchy-splash` request/answer/IPC protocol) |
| `ui/Splash.qml` | Centered `OMARCHY` + `381×67` LUKS password prompt, shake/ripples, progress bar |
| `ui/PixelField.qml` | Dual-canvas Bayer pixel field & `OMARCHY` wordmark etch renderer |
| `ui/PixelFieldModel.js` | Noise tables, 8×8 Bayer matrix, `81×19` wordmark bitmap, & 22 theme palettes |
| `ui/Password.qml`, `ui/Layouts.qml`, `ui/SplashColors.qml`, `ui/Eye.qml`, `ui/Keyboard.qml` | Key routing, XKB layout switcher, ESP color loader, & vector icons |
| `hook/omx-lukspage` | `mkinitcpio` install hook verifying `SHA256SUMS` & overlaying the UI bundle into the initramfs |
| `hook/zz-omx-lukspage.conf` | `mkinitcpio.conf.d` drop-in appending `omx-lukspage` when `omarchy-splash` is enabled |
| `SHA256SUMS` | Pinned SHA-256 manifest for all 11 boot-critical UI and hook files |
| `preview.sh`, `preview.qml` | Safe desktop preview using `QT_QUICK_BACKEND=software` |
| `install.sh`, `uninstall.sh` | Verify & stage immutable root bundle, rebuild boot images, or cleanly restore stock `omarchy-splash` |

---

## Installation & Usage

### Option 1: Install via Omarchy Plugin CLI + Apply Boot Hook
1. Add and enable the plugin from GitHub:
   ```bash
   omarchy plugin add https://github.com/linuxfruitsaladai/OMX-Lukspage.git --enable
   ```
2. Install the `mkinitcpio` boot-splash overlay and rebuild your boot images (`sudo`):
   ```bash
   ~/.config/omarchy/plugins/linuxfruitsaladai.omx-lukspage/install.sh
   ```

### Option 2: Clone & Install Standalone
```bash
git clone https://github.com/linuxfruitsaladai/OMX-Lukspage.git
cd OMX-Lukspage
./install.sh
```
*(Use `./install.sh --no-rebuild` to stage files without rebuilding boot images right away.)*

### Preview Safely Without Rebooting
```bash
./preview.sh
# Or if enabled as an Omarchy plugin:
omarchy-shell lukspage preview
```
- Type any password + **Enter** to preview the unlocking progress bar and wrong-password shake + red shockwave.
- Type `unlock` + **Enter**, or press **Esc**, to close the preview.
- Press **Tab** (or click the eye icon) to toggle password visibility, **Shift+Tab** to cycle keyboard layouts, and click the `OMARCHY` wordmark to cycle etch animations.

### Check Hook Status / Rebuild Manually
```bash
omarchy-shell lukspage status
sudo omarchy-update-boot-splash
```

### Updating
If installed via `omarchy plugin add`:
```bash
omarchy plugin update linuxfruitsaladai.omx-lukspage
~/.config/omarchy/plugins/linuxfruitsaladai.omx-lukspage/install.sh
```
If cloned manually:
```bash
git pull && ./install.sh
```

### Safe Removal
Restores Omarchy's stock `omarchy-splash` boot screen and rebuilds your boot images:
```bash
./uninstall.sh
# And if added as an Omarchy plugin:
omarchy plugin remove linuxfruitsaladai.omx-lukspage
```

---

## Dependencies & License

- **Required**: Omarchy (`omarchy-splash` hook), `quickshell`, `sway`, `seatd`, `noto-fonts`, and `mkinitcpio`.
- **License**: [MIT](LICENSE)
