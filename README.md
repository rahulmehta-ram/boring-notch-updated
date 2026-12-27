# Boring Notch (Updated Fork)

> An open-source fork of **[TheBoredTeam/boring.notch](https://github.com/TheBoredTeam/boring.notch)** (licensed under **GPL-3.0**) featuring draggable top/left/right edge snapping with a living-liquid orb transition, a vertical side-docked capsule, a redesigned vertical side HUD, a unified Notch Style & Color system, and independent width/height controls.

## Download (macOS DMG)

- **Direct download**: **[Download BoringNotch.dmg](https://github.com/rahulmehta-ram/boring-notch-updated/releases/latest/download/BoringNotch.dmg)** *(Apple Silicon / arm64, macOS 14 Sonoma or later)*
- **All releases**: https://github.com/rahulmehta-ram/boring-notch-updated/releases

### Install Steps

1. Download **BoringNotch.dmg** and open it.
2. Drag **Boring Notch** into your `/Applications` folder.
3. Because this build is not notarized with a paid Apple Developer ID certificate, macOS Gatekeeper may warn you on first launch. Remove the quarantine flag once in Terminal:

   ```bash
   xattr -dr com.apple.quarantine "/Applications/Boring Notch.app"
   ```

4. Launch **Boring Notch** from Applications.
5. *(Optional, for Volume / Brightness / Backlight / Mic HUD replacement)* Open **Settings → HUDs → Request Accessibility**, and enable **Boring Notch** in **System Settings → Privacy & Security → Accessibility**.

---

## Screenshots

| | |
| :---: | :---: |
| <img src="https://github.com/user-attachments/assets/25d38518-a17e-4610-8b23-9d24b9a49bd0" alt="Boring Notch Screenshot 1" width="420" /> | <img src="https://github.com/user-attachments/assets/06ff0502-8870-426b-8aa1-585443e90c87" alt="Boring Notch Screenshot 2" width="420" /> |
| <img src="https://github.com/user-attachments/assets/ca5a7d24-a8b7-4360-9da2-add950a3a4de" alt="Boring Notch Screenshot 3" width="420" /> | <img src="https://github.com/user-attachments/assets/91dc23ca-f6e8-4768-a57b-44310f88e23b" alt="Boring Notch Screenshot 4" width="420" /> |

---

## What's New in This Fork

- **Draggable Edge Snapping (Top / Left / Right)** — Press and drag any non-interactive area (over `4 pt`), use **Option-drag** anywhere, or drag the handle to move the notch to the **top**, **left**, or **right** edge (never the bottom). Position and edge are persisted across launches.
- **Liquid Drag & Morph (Stage 1)** — Detaches into a `52 pt` orb showing album art + waveform (or the app glyph when idle), with a magnetic curved latch neck near valid edges and smooth snap-back when released elsewhere. Respects Reduce Motion.
- **Vertical Side-Docked Capsule (Left & Right)** — Fully rounded capsule (`8 pt` from the screen edge, mirrored on the right) with 6 states: **Docked**, **Touch**, **Peek** (after hover delay), **Open**, **Shelf**, and smooth **Close**.
- **Redesigned Vertical Side HUD** — Tall vertical `8 pt` rounded level bar filling bottom-to-top with a `20 pt` icon and `12 pt` bold percentage (or `On` / `Off` for mic without a level). Supports dragging up/down for volume & brightness without moving the notch, plus muted slashed icons and existing accent/gradient/glow/percentage settings.
- **Compact Top Notch** — Rests at `~260×50 pt` with concave top shoulders, rounded bottom corners, album art on the left, waveform + stacked battery/percentage on the right, and expands cleanly to `~480×230 pt`.
- **Unified Notch Style & Color** — Single **Notch color** + **Outline** setting under **Appearance → Notch Style & Color** with `Black`, `Graphite`, `Silver`, `Blue`, `Purple`, and an inline `Custom` picker (saturation/brightness square, hue slider, hex field, eyedropper, and 13 preset dots). Applies live to top, side, HUDs, and liquid drag shapes with automatic light/dark text contrast.
- **Independent Size Sliders** — Separate **Width** and **Height** sliders (`80%–130%`, default `100%`) for Top small, Top big, Side small, and Side big, plus a single **Reset** button.
- **Reconnected Features** — Volume/brightness/backlight/mic HUDs, hover settings (`openNotchOnHover`, `minimumHoverDuration`, `enableHaptics`), battery/charging toggles and notifications, music sneak peek shortcut, **Calendar & Reminders**, **Camera Mirror**, and **trackpad gestures**.
- **Stability Fixes** — Prevented side-notch hover state resets during window repositioning and eliminated redundant `onChange` / `window.setFrame` update loops.

---

## How to Use

### Moving & Docking the Notch
- **Direct drag**: Click and drag any empty area of the top or side notch (moving more than `4 pt` starts the liquid drag; a quick click opens the panel).
- **Option-drag / Drag handle**: Hold `Option` and drag anywhere on the notch, or drag the centered handle bar.
- **Quick switch**: Right-click the notch → **Dock Edge** → choose **Top**, **Left**, or **Right**.

### Top & Side States
- **Top notch**: Hover (when `openNotchOnHover` is on) or click to expand; move away or swipe up on the trackpad to close.
- **Side notch**: Rests as a compact vertical capsule (`Docked`), grows slightly on hover (`Touch`), expands into a compact media card (`Peek`), and opens to full vertical controls on click (`Open`). Click outside or move away to close (stays open while scrubbing or dragging files).
- **Shelf**: Drag any file onto the notch to open the **Shelf** tab, or switch to **Shelf** manually.

### Colors, Outline & Sizes
- Open **Settings** (menu bar sparkle icon or gear icon inside the notch) → **Appearance**:
  - **Notch Style & Color**: Choose a preset or click **Custom** to pick any color using the inline picker, hex code, eyedropper, or preset dots. Toggle **Outline** on/off or hit **Reset** (`Graphite`, outline on).
  - **Size Configuration**: Independently tune **Width** and **Height** (`80%–130%`) for Top small, Top big, Side small, and Side big, or click **Reset**.

### HUDs, Calendar, Mirror & Gestures
- **HUDs**: Open **Settings → HUDs**, grant Accessibility access, and toggle **Replace system HUD**. Customize percentage, accent tint, gradient, and glow—both top and side HUDs honor these settings. On the side notch, drag the vertical bar up/down for volume or brightness.
- **Calendar & Reminders**: Enable **Calendar** in Settings, then click the calendar icon inside the open top or side notch.
- **Camera Mirror**: Enable **Mirror** in Settings, then click the camera icon inside the open notch.
- **Trackpad Gestures**: Two-finger swipe down/up on the top notch (or inward/outward on the side notch) to open and close.

---

## Original Project & Credits

This fork builds directly on **[TheBoredTeam/boring.notch](https://github.com/TheBoredTeam/boring.notch)** under the **GNU General Public License v3.0 (GPL-3.0)** ([LICENSE](./LICENSE)). All original commit history, attributions, and credits to the original creators and contributors (including Harsh Vardhan Goswami, Richard Kunkli, Alexander, and TheBoredTeam contributors) are preserved in this repository.

- Upstream repository: https://github.com/TheBoredTeam/boring.notch

---

## Upstream README (Reference)

<h1 align="center">
  <br>
  <a href="http://theboring.name"><img src="https://framerusercontent.com/images/RFK4vs0kn8pRMuOO58JeyoemXA.png?scale-down-to=256" alt="Boring Notch" width="150"></a>
  <br>
  Boring Notch
  <br>
</h1>


<p align="center">
  <a title="Crowdin" target="_blank" href="https://crowdin.com/project/boring-notch"><img src="https://badges.crowdin.net/boring-notch/localized.svg"></a>
  <img src="https://github.com/TheBoredTeam/boring.notch/actions/workflows/cicd.yml/badge.svg" alt="TheBoringNotch Build & Test" style="margin-right: 10px;" />
  <a href="https://discord.gg/c8JXA7qrPm">
    <img src="https://dcbadge.limes.pink/api/server/https://discord.gg/c8JXA7qrPm?style=flat" alt="Discord Badge" />
  </a>
  <a href="https://www.ko-fi.com/alexander5015">
    <img src="https://srv-cdn.himpfen.io/badges/kofi/kofi-flat.svg" alt="Ko-Fi" />
  </a>
</p>

<p align="center">
  <a href="https://trendshift.io/repositories/14815?utm_source=repository-badge&amp;utm_medium=badge&amp;utm_campaign=badge-repository-14815" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/repositories/14815" alt="TheBoredTeam%2Fboring.notch |    Trendshift" width="250" height="55"/></a>
</p>
<!--Welcome to **Boring.Notch**, the coolest way to make your MacBook's notch the star of the show! Forget about those boring status bars—our notch turns into a dynamic music control center, complete with a snazzy visualizer and all the music controls you need. It's like having a mini concert right at the top of your screen! -->

Say hello to **Boring Notch**, the coolest way to make your MacBook’s notch the star of the show! Say goodbye to boring status bars: with Boring Notch, your notch transforms into a dynamic music control center, complete with a vibrant visualizer and all the essential music controls you need. But that’s just the start! Boring Notch also offers calendar integration, a handy file shelf with AirDrop support, a complete MacOS HUD replacement and more!

<p align="center">
  <img src="https://github.com/user-attachments/assets/2d5f69c1-6e7b-4bc2-a6f1-bb9e27cf88a8" alt="Demo GIF" />
</p>

<!--https://github.com/user-attachments/assets/19b87973-4b3a-4853-b532-7e82d1d6b040-->
---
<!--## Table of Contents
- [Installation](#installation)
- [Usage](#usage)
- [Roadmap](#-roadmap)
- [Building from Source](#building-from-source)
- [Contributing](#-contributing)
- [Join our Discord Server](#join-our-discord-server)
- [Star History](#star-history)
- [Buy us a coffee!](#buy-us-a-coffee)
- [Acknowledgments](#-acknowledgments)-->

## Installation

**System Requirements:**
- macOS **14 Sonoma** or later
- Apple Silicon or Intel Mac

---

### Option 1: Download and Install Manually

<a href="https://github.com/TheBoredTeam/boring.notch/releases/latest/download/boringNotch.dmg" target="_self"><img width="200" src="https://github.com/user-attachments/assets/e3179be1-8416-4b8a-b417-743e1ecc67d6" alt="Download for macOS" /></a>

Once downloaded, open the `.dmg` and move **Boring Notch** to your `/Applications` folder.

> [!IMPORTANT]
> We don't have an Apple Developer account (yet 👀), so macOS will warn you that Boring Notch is from an unidentified developer on first launch. This is expected behavior.
>
> You'll need to bypass this before the app will open. You only need to do this once. Use one of the methods below.

---

#### Recommended: Terminal (Always Works)

This is the quickest and easiest method. It only requires a single command and works consistently for all users. System Settings can sometimes fail and won't work for non-admin users.

After moving Boring Notch to your Applications folder, run:

```bash
xattr -dr com.apple.quarantine "/Applications/Boring Notch.app"
```

Then open the app normally.

---

#### Alternative: System Settings

> [!NOTE]
> This method doesn't work for all users. If this doesn't work, use the Terminal method above.

1. Try to open the app — you'll see a security warning.
2. Click **OK** to dismiss it.
3. Open **System Settings** > **Privacy & Security**.
4. Scroll to the bottom and click **Open Anyway** next to the Boring Notch warning.
5. Confirm if prompted.

---

### Option 2: Install via Homebrew

You can also install using [Homebrew](https://brew.sh). The Homebrew installation automatically bypasses the macOS security warning described above.

```bash
brew install --cask TheBoredTeam/boring-notch/boring-notch
```

## Usage

- Launch the app, and voilà—your notch is now the coolest part of your screen.
- Hover over the notch to see it expand and reveal all its secrets.
- Use the controls to manage your music like a rockstar.
- Click the star in your menu bar to customize your notch to your heart's content.

## 📋 Roadmap
- [x] Playback live activity 🎧
- [x] Calendar integration 📆
- [x] Reminders integration ☑️
- [x] Mirror 📷
- [x] Charging indicator and current percentage 🔋
- [x] Customizable gesture control 👆🏻
- [x] Shelf functionality with AirDrop 📚
- [x] Notch sizing customization, finetuning on different display sizes 🖥️
- [x] System HUD replacements (volume, brightness, backlight) 🎚️💡⌨️
- [ ] Bluetooth Live Activity (connect/disconnect for bluetooth devices) 
- [ ] Weather integration ⛅️
- [ ] Customizable Layout options 🛠️
- [ ] Lock Screen Widgets 🔒
- [ ] Extension system 🧩
- [ ] Notifications (under consideration) 🔔
<!-- - [ ] Clipboard history manager 📌 `Extension` -->
<!-- - [ ] Download indicator of different browsers (Safari, Chromium browsers, Firefox) 🌍 `Extension`-->
<!-- - [ ] Customizable function buttons 🎛️ -->
<!-- - [ ] App switcher 🪄 -->

<!-- ## 🧩 Extensions
> [!NOTE]
> We’re hard at work on some awesome extensions! Stay tuned, and we’ll keep you updated as soon as they’re released. -->

## Building from Source

### Prerequisites

- **macOS 15.6 or later**
- **Xcode 26 or later**

### Installation

1. **Clone the Repository**:
   ```bash
   git clone https://github.com/rahulmehta-ram/boring-notch-updated.git
   cd boring-notch-updated
   ```

2. **Open the Project in Xcode**:
   ```bash
   open boringNotch.xcodeproj
   ```

3. **Build and Run**:
    - Click the "Run" button or press `Cmd + R`. Watch the magic unfold!

## 🤝 Contributing

We’re all about good vibes and awesome contributions! Read [CONTRIBUTING.md](CONTRIBUTING.md) to learn how you can join the fun!

## Join our Discord Server

<a href="https://discord.gg/GvYcYpAKTu" target="_blank"><img src="https://iili.io/28m3GHv.png" alt="Join The Boring Server!" style="height: 60px !important;width: 217px !important;" ></a>

## Star History
<!-- BROKEN: GitHub now restricts the stargazer API for privacy reasons
<a href="https://www.star-history.com/#TheBoredTeam/boring.notch&Timeline">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline" />
 </picture>
</a>
-->
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-dark.svg">
   <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-light.svg">
   <img src="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-light.svg" alt="TheBoredTeam/boring.notch GitHub star history">
 </picture>

## Support us on Ko-fi!
<!-- <a href="https://www.buymeacoffee.com/jfxh67wvfxq" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-red.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a> -->
<a href="https://www.ko-fi.com/alexander5015" target="_blank"><img src="https://github.com/user-attachments/assets//a76175ef-7e93-475a-8b67-4922ba5964c2" alt="Support us on Ko-fi" style="height: 70px !important;width: 346px !important;" ></a>

## 🎉 Acknowledgments

We would like to express our gratitude to the authors and maintainers of the open-source projects that made this possible. 

## Notable Projects
- **[MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter)** –  An open-source project that allowed us to use the Now Playing source in macOS 15.4+
- **[NotchDrop](https://github.com/Lakr233/NotchDrop)** – An open-source project that has been instrumental in developing the first version of the "Shelf" feature in Boring Notch.

For a full list of licenses and attributions, please see the [Third-Party Licenses](./THIRD_PARTY_LICENSES.md) file.

### Icon credits: [@maxtron95](https://github.com/maxtron95)
### Website credits: [@himanshhhhuv](https://github.com/himanshhhhuv)

- **SwiftUI**: For making us look like coding wizards.
- **You**: For being awesome and checking out **boring.notch**!

