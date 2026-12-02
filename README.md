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
- **Zero edits to `/usr/share/omarchy/`**: Instead of patching packaged Omarchy files (which `omarchy update` overwrites), OMX-Lukspage keeps your system stock files intact and overlays its UI inside the initramfs via `mkinitcpio`.
- **Pre-extraction Protected Staging & Verification**: `install.sh` refuses to self-elevate or run from a user-writable checkout. You download the release archive into a private `mktemp -d` directory, copy it into a unique `0700` `root:root` staging directory (`sudo mktemp -d /run/omx-lukspage-stage.XXXXXX`), verify the protected `root:root` copy's SHA-256 against the pinned digest before extraction, and pass `--trust-sums-sha256` (the external digest of `SHA256SUMS`). `install.sh` verifies root ownership, non-writable permissions, and all 13 files (`install.sh`, `uninstall.sh`, `ui/*`, `hook/*`) against `SHA256SUMS` before installing anything.
- **Immutable Root Bundle**: The verified payload is atomically installed as a read-only (`0555`/`0444`) `root:root` bundle at `/usr/local/share/omx-lukspage/`, and `/etc/initcpio/install/omx-lukspage` re-verifies `/usr/local/share/omx-lukspage/SHA256SUMS` and `root` ownership on every `mkinitcpio` / `omarchy-update-boot-splash` build before overlaying files onto `/usr/lib/omarchy-splash/ui/` inside the initramfs.
- **Automatic Theme Sync**: Reads `/run/omarchy-splash/colors` (injected at boot from the ESP credential updated by `omarchy theme set`), matching `(background|accent)` signatures against all 22 stock `THEME_PALETTES` and computing a harmonious 6-tone palette for custom themes.
- **Full Protocol Compatibility**: Preserves `/run/omarchy-splash/{request,answer,ready,dismissed,message,colors}`, `Esc` console fallback, `Shift+Tab` layout switching, and `splash.progress` IPC for seamless handoff to `startup-cover.qml`.

---

## Requirements

- **Omarchy with `omarchy-splash`** active in `mkinitcpio` `HOOKS` (standard on encrypted x86 Omarchy installs; systems using systemd-initramfs + Plymouth such as Apple Silicon are not supported).
- **Packages** (included with Omarchy's boot splash): `quickshell`, `sway`, `seatd`, `noto-fonts` (`/usr/share/fonts/noto/NotoSansMono-Regular.ttf`), `mkinitcpio`, and `omarchy-update-boot-splash`.
- **`sudo` privileges** when creating the `0700` `root:root` staging directory under `/run`, verifying and installing `/usr/local/share/omx-lukspage/`, `/etc/initcpio/install/omx-lukspage`, and `/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf`, and rebuilding boot images (or running `/usr/local/share/omx-lukspage/uninstall.sh`).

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
| `SHA256SUMS` | Pinned SHA-256 manifest for all 13 boot-critical & installer files (`install.sh`, `uninstall.sh`, `ui/*`, `hook/*`) |
| `preview.sh`, `preview.qml` | Safe desktop preview using `QT_QUICK_BACKEND=software` |
| `install.sh`, `uninstall.sh` | Root-stage verifier & immutable bundle installer, and root uninstaller |

---

## Installation & Usage

### 1. Optional: Install the Companion Omarchy Shell Plugin
Adds `omarchy-shell lukspage status` and `omarchy-shell lukspage preview` (runs unprivileged in `omarchy-shell`):
```bash
omarchy plugin add https://github.com/linuxfruitsaladai/OMX-Lukspage.git --enable
```

### 2. Install the Verified LUKS Boot-Splash Bundle
Always verify the release archive and trust anchor **before** granting `sudo`, and never run `install.sh` as root directly from a user-writable checkout.

1. **Download the `v1.0.3` release archive into a private temporary directory, move it into a `0700` `root:root` stage under `/run`, and verify the protected copy's pinned SHA-256 digest before extraction**:
   ```bash
   stage_dl="$(mktemp -d)"
   gh release download v1.0.3 -R linuxfruitsaladai/OMX-Lukspage -p omx-lukspage-v1.0.3.tar.gz -D "$stage_dl"
   stage_root="$(sudo mktemp -d /run/omx-lukspage-stage.XXXXXX)"
   sudo install -m 0600 -o root -g root "$stage_dl/omx-lukspage-v1.0.3.tar.gz" "$stage_root/omx-lukspage-v1.0.3.tar.gz"
   rm -rf "$stage_dl"
   printf '%s  %s\n' \
     '7a534fd60a679a2ed02884be13115772c9a5fe671728e9cb23fd5966fab7860e' \
     "$stage_root/omx-lukspage-v1.0.3.tar.gz" | sudo sha256sum -c -
   ```
2. **Extract inside the protected `root:root` stage and run the verified installer**:
   ```bash
   sudo tar --no-same-owner -xzf "$stage_root/omx-lukspage-v1.0.3.tar.gz" -C "$stage_root"
   sudo "$stage_root/install.sh" \
     --trust-sums-sha256 072b18acf8cd16c741f8de87e285387ecf3bc454c3990e5c914557ab755cf35d
   sudo rm -rf "$stage_root"
   ```
   *(Pass `--no-rebuild` to `install.sh` to stage files without rebuilding boot images right away.)*

### Preview Safely Without Rebooting
```bash
./preview.sh
# Or if enabled as an Omarchy plugin:
omarchy-shell lukspage preview
```
- Type any password + **Enter** to preview the unlocking progress bar and wrong-password shake + red shockwave.
- Type `unlock` + **Enter**, or press **Esc**, to close the preview.
- Press **Tab** (or click the eye icon) to toggle password visibility, **Shift+Tab** to cycle keyboard layouts, and click the `OMARCHY` wordmark to cycle etch animations.

### Check Hook Status / Verify Bundle / Rebuild Manually
```bash
omarchy-shell lukspage status
(cd /usr/local/share/omx-lukspage && sha256sum -c --strict SHA256SUMS)
sudo omarchy-update-boot-splash
```

### Updating
If installed via `omarchy plugin add`:
```bash
omarchy plugin update linuxfruitsaladai.omx-lukspage
```
Then repeat step 2 above with the latest verified release tag and its `SHA256SUMS` digest.

### Safe Removal
Restores Omarchy's stock `omarchy-splash` boot screen and rebuilds your boot images using the root-owned uninstaller:
```bash
sudo /usr/local/share/omx-lukspage/uninstall.sh
# And if added as an Omarchy plugin:
omarchy plugin remove linuxfruitsaladai.omx-lukspage
```

---

## Dependencies & License

- **Required**: Omarchy (`omarchy-splash` hook), `quickshell`, `sway`, `seatd`, `noto-fonts`, and `mkinitcpio`.
- **License**: [MIT](LICENSE)
