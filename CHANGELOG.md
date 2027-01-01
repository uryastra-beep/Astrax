# Changelog

## 1.20.0

- **Astrax Hyperdrive**: a game mode in `SUPER+C` > Astrax > Hyperdrive (and `astrax-hyperdrive`). By hand or automatic (off by default): closes the Dock, turns off blur, shadows and animations, uses the performance power profile and, with `dmemcg-booster`, gives the game video memory first. Everything is restored afterwards.
- Terminal widgets: each combo can now be one window (`run-tw1.sh`, `run-tw2.sh`), split with the new `slide` command (several TUIs in one terminal).
- Terminal widgets have a see-through background (75% opacity, `ASTRAX_TW_OPACITY`).
- `t-widgets` no longer freezes kitty or PipeWire clients when it pauses a combo, so widget windows stop closing and audio does not stall.
- Fixed the shell and terminal rows of the Gengar widget's fastfetch.

## 1.19.4

- SUPER+arrows no longer jump to the other screen: each screen is its own canvas, so with nothing further in that direction the arrow wraps round on the same screen (tiled workspaces keep focus on the screen too).
- The Dock stays hidden (autohide) while the Infinite Canvas is on, until the mouse reaches the edge.
- Astrax Store (`astrax-store`): app store in QML for pacman, Flathub and AUR, with an Astrax skin and an iShell skin.
- Astrax Wallpapers (`astrax-wallpapers`): gallery of wallpapers from Wallhaven, Bing, NASA APOD and Wikimedia Commons, AI-filtered as far as a source allows (curated sources, word filter, Wallhaven only before Sept 2022), with advanced filters (color, size, ratio, favorites, format). Saves to the wallpaper folder; nothing is applied automatically.

## 1.19.3

- `t-widgets watch` also pauses a combo that is on another workspace or hidden behind an app window (so the HDMI combo stops while you are elsewhere), and moves widgets back when Hyprland squeezes them out of place (`watch nofix` turns that off).

## 1.19.2

- `s-text "text"`: big scrolling banner in the terminal (`Hola ★ Hola ★ ...`), drawn smooth with a real bold font (Pillow; blocky fallback), right to left by default, fits any terminal size.
- `t-widgets hdmi` / `t-widgets hdmi close`: the tw2 combo as a 2x2 grid for a 1920x1080 HDMI screen, started only on request.- The Dock no longer lists terminal widgets (`astrax-tw<N>-*`, so tw1, tw2, tw3...) nor counts them as windows covering the screen.

## 1.19.1

- `t-widgets watch`: pauses the terminal-widget combos that are out of view (tw1 while you are on tw2 and the other way round) and resumes them when you come back, so they do not both use the CPU.
- Terminal widgets tw2: Gengar, lavat, cava and a second waveform in the same purples, as a combo below tw1 (`terminal-widgets/tw2/`, `t-widgets reset` starts and places it).
- Terminal-widget groups (`terminal-widgets/groups.json`): with the Infinite Canvas on, `SUPER+arrows` treats a combo such as tw1 (oscilloscope + Gengar + Gargantua) as one window and centres the whole group. Each screen is its own canvas: when there is no window further in that direction, the arrow hops to the neighbouring screen and centres what is there (e.g. `SUPER+left` from the HDMI screen goes to the laptop screen and its widgets).
- New `SUPER+C` > Astrax > **Windows** tab: choose the window style (Astrax macOS look or plain Hyprland), border colour and size, rounded corners, focused/unfocused opacity and title bar height, for all windows or for one app at a time; pick kitty to give the terminal a solid background (black, gray, purple, blue, green or the theme colour) instead of the transparent default. Nothing changes until you touch it; "Back to the Astrax look" clears everything. Also `astrax-windows` on the command line.
- `t-widgets reset` puts the terminal widgets back in place after you move them (`t-widgets list` shows where each one is and where it belongs).
- **Infinite Canvas (optional).** `SUPER+C` > Astrax > Infinite Canvas: zoom and pan for floating windows
  (Infinite Canvas for Hyprland by sarodscommits, MIT). Astrax does not bundle it: the tab (or
  `astrax-canvas install`) downloads the audited commit, checks it, builds its plugins against your
  Hyprland and loads them only when they match. While it is on it replaces the previous infinite-desktop
  daemon and keeps its keys; zoom is `CTRL+SUPER+wheel` / `CTRL+SUPER+=`, `-`, `0` so `SUPER+wheel` still
  switches workspaces. Turning it on or off applies at the next login. `astrax-canvas uninstall` removes it.

## 1.19.0

- **Terminal widgets.** Waveform oscilloscope, the Interstellar black hole (Gargantua) as animated ASCII (ray
  traced, nothing downloaded) and a rotating 3D mascot + `fastfetch` (bring your own model). They fit their
  font size to the window. See `terminal-widgets/README.md`.
- **SDDM login theme (optional).** `system/sddm/astrax`: wallpaper, iPhone-style clock and a Liquid Glass
  password pill. Installed only on request (`system/sddm/install-sddm.sh`).
- **Astrax settings group in the guide.** Dynamic Island and macOS Dock now live under one **Astrax** tab.
- **`SUPER+G`** opens the island's overview (same as the double right click).
- **Lava wallpaper audio.** The visualizer input is `source = auto` (follows the default output) instead of a
  fixed EasyEffects sink.
- **Perf.** `app-switcher-watchdog.sh` no longer runs `qs list --all` (~160 ms of CPU) every 10 s while the
  switcher is alive.
  The oscilloscope no longer rewrites identical frames (idle ~0 CPU instead of ~20 %) and Gargantua caches its
  16 s loop (~28 % -> ~0.6 % of a core), both byte-identical to before. The Dock's Trash probe is one `find`
  instead of `sh`+`ls`+`head`.
- **Serpantinum 2.7.3 perf patches** in `patches/serpantinum-2.7.3/` (lyrics bridge read through inotify
  instead of ~190 `bash -c cat` per minute, fewer uniform uploads in the visualizer). Output unchanged.
- **Gargantua matches the other widgets.** The black hole uses the oscilloscope's purple palette, and a
  `Now playing: title - artist  0:30 [----o      ] 1:10` row (from MPRIS, read-only) shows under both the black hole
  and the lyrics. The black hole is two rows shorter to leave room for it.
- **Lyrics in the Gargantua widget.** When the song has synced lyrics (word-by-word or syllable-by-syllable) the
  widget shows the word being sung, big, in solid purple blocks, instead of the black hole, and the black hole returns when there are none.
  Read-only (needs the optional iPhone/island pack's `island-lyrics.py`).
- **Dock.** The terminal widgets' windows (`astrax-oscope`, `astrax-gargantua`, `astrax-gengar`) no longer show up
  in the Dock.

## 1.18.0

- **Liquid Glass, iOS 26 style.** A new shared shader family for the Dock, the Dynamic Island and the iPhone
  clock: blurred backdrop, more vivid colour, per-channel chromatic aberration, thick refraction, a lens
  over the whole surface and a specular line. The glass samples a clean copy of the desktop (wallpaper +
  windows, no widgets, dock or island) so it never captures itself. Shared code lives in the new
  `~/.config/astrax-common/` (`lg/`, `motionblur/`). Still and lava wallpapers are tested; video/gif
  wallpapers are implemented but untested. Not covered yet: the lock-screen and SDDM clocks.
- **Astrax settings (`SUPER+SHIFT+C`).** The settings window is now in the repo (it was missing, although the
  island's hub already opened it). New **Liquid Glass** page (Old / New, refraction, chromatic aberration,
  lens, edge shine, frost, vividness): changing a value runs `lg-apply.py`, which rebuilds the shaders and
  reloads the Dock, the island and the clock. It needs `qsb` (`qt6-shadertools`, now installed by
  `install.sh`). New **Blur motion** page.
- **Blur motion.** Real motion blur on the Dock icons, the Dynamic Island pill and the desktop widgets
  (off by default).
- **iPhone clock.** The glass shows its own copy of the wallpaper. A changing digit now disappears almost at
  once and the new one is revealed from the bottom up. New **Ticks (iPhone)** widget variant: the changing
  digit rolls like the iPhone's time-picker drum.
- **Dock.** New Trash tile: drop files on it to trash them (recoverable), right-click for Empty Trash.
- **Lava wallpaper.** Its time is the wall clock, so the Liquid Glass copies of the lava match it.
- Re-apply after a Serpantinum update: `patches/serpantinum-Widget.qml-blur-motion.patch` (new) and
  `patches/serpantinum-WidgetRegistry.qml-ios-clock.patch` (now also adds the Ticks variant).
- `assert-install.sh` checks the shared folder, `qsb` and the settings app.

## 1.17.1

- **Dynamic Island: lyrics list.** `IslandLyrics.qml` shows the lyrics as a scrolling list: the line being
  sung is big and bright, its words light up as they pass, the lines around it are dimmed and everything
  glides to the next line. The music card grows taller when lyrics are on.
- **Scrubbing.** Drag the progress line on the music card to seek; on release it stays where you dropped
  it until the player catches up (no more jump back).
- **Ask panel: paste.** `Ctrl+V` (or `Shift+Insert`) attaches a file or image from the clipboard
  (`clip-attach.sh`); plain text pastes as usual.
- **Controls fix.** Brightness and volume sliders move only while you drag them. Touchpad inertia no
  longer makes them drift on their own.

## 1.17.0

- **Dynamic Island: Argon redesign.** Every panel was redrawn with shared components (`ArgonGlow`,
  `ArgonHeader`, `ArgonBar`, `ArgonIconButton`). The expanded music card has the blurred cover rising
  and falling behind it, a progress wave, the icon of the app that is playing and lyrics off by default,
  and the notch shoulders take the colour of the island's border. The whole UI is in English.
- **Ask panel (1 click).** Click the idle island (double click while music is playing) to ask Claude or
  Codex one question from the island. `control-ask.sh` runs `claude -p --model haiku` or
  `codex exec ... -s read-only` (`codex` from your `PATH`, with the copy bundled in the desktop app as a
  fallback). Setup and troubleshooting in the README ("Connect Claude and Codex to the Dynamic Island").
- **Hub (double right click)** with tabs: Web, Notifications, Clipboard, Widgets, Controls, Call and the
  Overview. New `hub-weather.py`; `control-calendar.py` is optional (`calendarIcs` in
  `~/.config/astrax-island/control.json`). **Files Shelf** (triple right click) redesigned.
- **Translator (`Super+T`).** `TranslatorPanel.qml` + `translate.py`, no AI: it uses `translate-shell`
  (Google first, Bing as backup), translates as you type, takes the selected text when it opens, 10
  languages, `Ctrl+Enter` copies. Nothing is stored. New bind and `binds.json` entry.
- **More panels reachable by IPC** (no default keys, see the README): clipboard history, emoji picker
  (system emoji font), quick actions, AI monitor (`ai-monitor.py`), idle strip and notification history.
- **Fixes.** A double click no longer counts as a triple (`registerLeftClick`). Copying from the emoji
  panel works (`wl-copy` detached, `preventStealing` on the rows). Every `wl-paste` in `clip-event.sh`
  has a 3 s timeout: a hung `wl-paste` used to block every "copied" notice.
- `THIRD_PARTY_NOTICES.md` lists where the Claude and Codex logos come from.

## 1.16.0

- **Serpantinum 2.4.2.** The installer is now pinned to the `v2.4.2` tag (commit `05d6470`). Every
  Astrax override of a Serpantinum file was merged onto it with a 3-way merge (base: the old pin).
  Hand-resolved: `GeneralTab` (keeps the cursor style block, drops the "Copy settings" row that
  upstream removed), `Lock.qml` (keeps the secure-lock marker; the keyboard layout poller is gone
  upstream), `Main.qml` (keeps `lyrics` and per-screen `autohide`), `Lyrics.qml` (keeps the Liner /
  Spotify bridge reader), `SystemPanelPowerActions` (keeps the power wave), `WallpaperEngine` (keeps
  the per-screen pause / audio rules on top of the new transition code), `WidgetRedactor` (keeps
  dragging a widget partly off screen, plus the new snap box). The two Visualizer faces now use
  upstream's (they already used the shared `Visualizer`, which keeps the song-mode gradients).
  `scripts/wallpaper/matugen_reload.sh` is gone: 2.4.2 removed it. All `patches/serpantinum-*.patch`
  were regenerated against the new pin.
- **iPhone clock widget.** New Clock variants, **iPhone** and **iPhone (no date)**: tall stroke digits
  in iPhone lock screen style, made of real Liquid Glass (a shader that refracts the screen behind
  them, from a live `ScreencopyView` capture; some GPU), with an inner white vignette, a sub-pixel
  white outline, 12h time with no leading zero, rounded tips and a per-digit 220 ms fade. The date
  follows the system locale. New files: `ClockFaceIOS.qml`, `ClockFaceIOSNoDate.qml`,
  `glass-glyph.frag` (+ `.qsb`). The variant entries are in `WidgetRegistry.qml`; a Serpantinum update
  overwrites it, and `patches/serpantinum-WidgetRegistry.qml-ios-clock.patch` re-applies them.

## 1.15.1

- **Reactive cursor builds on Hyprland 0.57.** The patched hypr-dynamic-cursors is ported to the new
  render-context and window APIs (merged with upstream `2a8d0b7`). `plugins/dynamic-cursors/src` targets
  0.57; the previous port stays in `src-hl056` for 0.56.x, and the Makefile picks one from the installed
  Hyprland version. If the build fails anyway, `plugins.lua` keeps falling back to the stock hyprpm plugin.
  Fixes the clean-Arch CI failure of `assert-install.sh` (plugin built / built against the installed headers).

## 1.15.0

- **Dynamic Island: Notch mode.** New `shape` option in `SUPER+C` > Dynamic Island > Shape:
  `island` (default, nothing changes) or `notch`, with `notchWidth` (100-460, default 200) and
  `notchHeight` (24-64, default 34). The notch hangs from the top edge of the screen, grows like the
  island in every mode, and the hover / press bubble pivots on the top edge so it stays glued to the
  screen. With Liquid Glass on, panels come out of the notch: a black strip that fades into the glass
  and two concave 12 px shoulders that share the panel's shape, glass and rim. New shader
  `glass-notch3.frag` (+ compiled `.qsb`; the name is versioned on purpose, Qt caches a
  `ShaderEffect` by URL). `assert-install.sh` checks it.

## 1.14.0

- **Serpantinum 2.3.0.** The installer is now pinned to commit `ec45c01` (the `v2.3.0` tag plus 23
  later commits of its master), and every Astrax override of a Serpantinum file was merged onto it:
  clean 3-way merges for most, hand-resolved for `GuidePopup`, `GuideSidebar`, `GeneralTab`,
  `Lyrics.qml` (keeps the blocklist, ratings, Liner and the new stale-cache fix), `Lock.qml` (keeps
  the secure-lock marker), `Bar.qml` (per-screen autohide), `MusicFaceLyricsSimple` and
  `WidgetRegistry` (keeps Lyrics / Unimatrix / Lavat next to the new Notes widget). The matugen
  config overrides are gone: 2.3.0 no longer overwrites your fastfetch config. All
  `patches/serpantinum-*.patch` were regenerated against the new pin.
  The Super+C tabs (Dynamic Island, macOS Dock) work in the in-shell settings panel, which 2.3.0 still
  opens by default.
- **macOS Dock**: smooth animation when apps are added or removed. A new app opens its gap from the
  centre and its icon grows up from the bottom with a fade (320 ms); an app that closes or is
  unpinned shrinks down with a fade and the gap closes (230 ms). The glass background widens with
  it. Icons already there at startup, and any that appear in the first 1.5 s, are not animated.
  The Dock now uses a stable list model instead of recreating every icon on each change.

## 1.13.0

Big Dynamic Island update, plus an independent macOS-style Dock.

- **Super and Alt+Tab in the island**: app launcher (five per row) and window switcher (four per
  row) with Liquid Glass selectors; `astrax-launcher` and `astrax-app-switcher` route to the island
  when it is on and keep their own panels when it is off.
- **Overview** (double right click): clock, batteries, Wi-Fi / Bluetooth, local screen-time
  estimate, system and storage, files shortcut; widgets can be toggled and reordered.
- **Files Shelf** (triple right click): eight groups of four files, copy or drag a whole group.
- **Notification stack**: new notifications on top of the older ones, three visible at a time.
- **Lyrics in the island** (`IslandLyrics.qml`): optional; needs the helper of `astrax-iphone`,
  and shows nothing without it.
- **New Liquid Glass shader** (`glass-soft-blur`); the old `glass.frag` is removed. The compositor
  side is `config/island-blur.lua` (the island's backdrop blur, Serpantinum's liquid-glass blur,
  and sharp-transparent mode keeping the island's blur). **Liquid Glass is unavailable while `opti`
  is on**: the island and the Dock ignore their glass setting, the Super+C switches are greyed out,
  and the blur script leaves passes and size to opti; `opti` tells it when it switches. It comes
  back by itself when opti is turned off. `tests/test-glass.sh` covers it.
- **Gestures**: one click = media (0.5 s wait), triple left = history, double right = Overview,
  triple right = Files Shelf, a click outside compacts without blocking apps (`binds-island.lua`).
- **App icons** in the launcher / switcher with an optional Apple-style pack. The pack is NOT in
  the repository: `astrax-icons install` downloads it to `~/.local/share/astrax/icons/`;
  without it the normal icons are used.
- **macOS-style Dock** (`astrax-mac-dock`): independent from Serpantinum's Dock, its own
  `macDock` settings, user service installed but disabled until it is turned on in
  `SUPER+C` > macOS Dock. New `MacDockTab.qml`; `DockTab.qml` links to it.
- **Overrides and patches** for the Serpantinum 2.2.12 pin: `NotificationManager`,
  `NotificationPopups`, `GuidePopup`, `GuideSidebar`, `DockTab`, `OsdController` (patches in
  `patches/`); `IslandTab.qml` and `MacDockTab.qml` are new files.
- **Installer**: copies the island and the Dock, installs the Dock service (not enabled), adds
  `inotify-tools`, makes the helper scripts executable, and mentions the two optional commands.
  `assert-install.sh` checks all of it, including that no Apple artwork or iPhone bridge was shipped.
- Not tested live by the author for this release: Bluetooth and USB events, a real charger, and the
  expanded music view.

**Current Serpantinum version: 2.2.12.**

## 1.12.0

Dynamic Island update.

- **App icons**: notifications and the list show each app's real icon (from its `.desktop` entry);
  without one, a generated squircle with a gradient and the app's initial.
- **File activity**: downloads with live progress (`.crdownload` / `.part`), and files added,
  modified, renamed or deleted, with bursts grouped ("12 items"). Watches Downloads, Documents and
  Desktop (Pictures, Videos and Music optional; missing folders are skipped). SQLite sidecars
  (`-wal`, `-shm`, `-journal`), `.lock` / `.lck` and anything that lives under 2 s are ignored.
- **Clipboard**: copy, cut and paste of text, images (thumbnail) and files. Copies that a password
  manager marks as secret are not announced.
- **Paste notice**: two non-consuming binds (`Ctrl+V`, `Ctrl+Shift+V`, in
  `config/binds-island.lua`) only tell the island; the key reaches the app as before.
- **Activity list**: triple-click the island, or `qs -c astrax-island ipc call island toggleList`.
  Notifications, files, clipboard and devices by time; click outside to close.
- Clicking a notification runs its default action or brings the app to the front; action buttons;
  Serpantinum's `island` IPC (activate / action / dismiss / list / clear), in the updated
  `NotificationManager.qml` and its regenerated patch.
- **Settings** (`SUPER+C` > Dynamic Island): switches for Files and Clipboard, watched folders, X/Y
  sliders, a dropdown position selector, refraction.
- The island's child processes run with `setpriv --pdeathsig TERM`, so restarting it leaves no
  orphans.
- Installer: adds `inotify-tools` (the others were already there) and makes `clip-event.sh`
  executable; `assert-install.sh` checks both.
- Not tested live: a real Chrome / Firefox download with progress, the paste notice with a real
  keyboard, and real Bluetooth / USB / charger events.

**Current Serpantinum version: 2.2.12.**

## 1.11.0

- **Dynamic Island (`astrax-island`).** A black pill at the top of the screen that shows
  notifications, volume / microphone / brightness, Caps and Num Lock, airplane mode, charging and
  low battery, Bluetooth, USB and music (compact or expanded). It replaces Serpantinum's
  notification popups and OSD. Clicking a notification runs its default action (screenshot and
  recording notifications open the folder), right-click dismisses it, and action buttons show under
  the text.
- **Liquid Glass (optional, off by default)**: blur behind the pill plus a refraction shader on the
  edge; one screen capture, taken only while glass is on.
- **Settings in `SUPER+C` > Dynamic Island**: a switch per kind of notice, X/Y sliders, screen
  selector, glass / opacity / refraction, bounce, margin, duration, follow monitor, hide when idle.
- New Serpantinum overrides: `GuidePopup.qml` (registers the tab), `GuideSidebar.qml` (falls back
  to the tab name when there is no translation), `OsdController.qml` (does nothing when the island
  replaces the OSD), `IslandTab.qml` (new); `NotificationManager.qml` and `NotificationPopups.qml`
  send events to the island. `patches/serpantinum-*-island.patch` re-apply them against the pinned
  Serpantinum 2.2.12.
- Not tested live yet: real Bluetooth and USB events, plugging the charger, the bubble effect, the
  expanded music view, and bringing the app to the front for a notification without actions.

**Current Serpantinum version: 2.2.12.**

## 1.10.0

- **Liner support (optional, unofficial, not affiliated with Liner).** `liner-bridge` opens
  [Liner](https://tryliner.fun) with a private DevTools pipe (no network port), injects one reporter
  script (kept only in memory) and detaches. The reporter sends the real audio position and the
  lyrics Liner already downloaded to `127.0.0.1:8778`, and `liner-bridge` writes them where the bar
  lyrics module reads them. Liner's syllable timing is shown syllable by syllable ("Cu", "Cuan",
  "Cuando"). Nothing of Liner is modified or redistributed. See `docs/liner.md`.
- **Background vocals (adlibs) word by word.** The lines shown under the main lyric build up as they are sung ("and", "and i", "and i wanna"...), and syllable by syllable with Liner. Only when the adlib has per-word timing; without it, it shows whole, never estimated.
- **MPRIS mirror "Liner"** (`org.mpris.MediaPlayer2.astrax_liner`): Chromium sometimes drops
  Liner's title, artist or cover from MPRIS. The mirror always has them and forwards play, pause,
  next, previous and seek to Chromium's own player.
- **Lyrics.qml / LyricsFace.qml**: each bridge is read only for its own player (a song that played
  earlier on Spotify no longer wins over Liner's data); background vocals are built word by word
  and only when they have per-word timing; syllable boundaries drive the redraw timing.
- **Star ratings and best lyrics**: click the bar lyrics module to rate the sync 1-5 (a small star
  shows for a minute after a song ends). `astrax-lyrics-rating` keeps the ratings in
  `~/.config/astrax/lyrics-ratings.json` and the best lyrics in `~/.local/share/astrax/best-lyrics/`.
  Lyrics with 4-5 stars are used on any player. The best lyrics keep the highest score any player
  gave them, only lyrics with more stars replace them, and the same song is recognised even if the
  artist is spelled differently or the duration differs by up to 3 s.
- **Installer**: new optional "Liner" step (off with `--non-interactive`, `ASTRAX_LINER=1` turns it
  on); `scripts/liner/install-liner.sh` installs `playerctl python-dbus python-gobject fuse2`,
  downloads Liner's official AppImage (sha512 checked) and creates a menu entry that starts it
  through `liner-bridge`. `liner-bridge` and `astrax-lyrics-rating` are linked into `~/.local/bin`.
- `astrax-help` and `astrax-doctor` know the new commands; `patches/serpantinum-Lyrics.qml-eligible.patch`
  is regenerated against the pinned Serpantinum 2.2.12.
- Tests: `tests/test-liner.sh` (ratings in an isolated HOME; the mirror on a private session bus
  with a fake Chromium in another process), added to CI.
- The mirror always reports `CanGoNext/CanGoPrevious/CanPlay/CanPause/CanSeek` as true: Quickshell reads them once, so announcing "can't" while Stopped left the music widget's buttons dead.
- Tested with Liner 0.1.35. Newer Liner versions (0.1.40 exists) may need adjustments. The installer always downloads the latest from `latest-linux.yml`.
- Known limits: Liner updates itself, and if it changes where it stores lyrics the bridge stops
  reading them without a warning; while a DevTools session is attached Chromium does not publish
  the title to MPRIS, so the bridge attaches only to inject and lets go.

**Current Serpantinum version: 2.2.12.**

## 1.9.0

Quality-of-life tools; none of them touches Serpantinum's code or the shaders.

- **`astrax-doctor`**: one read-only command that checks the install and prints a `fix:` line for
  everything that is off: Astrax and Serpantinum versions against the pinned one, Serpantinum
  overrides that drifted from the repo, whether `p1`/`p2` are connected outputs, the cursor plugin
  against the installed Hyprland headers, the commands in `PATH`, Glass Lyrics in Spicetify and
  whether any backup exists. `-q` prints only warnings and failures; it exits 1 on a failure.
- **`astrax-monitors`**: lists the connected outputs and sets `MONITOR1`/`MONITOR2` (p1/p2) in
  `variables.lua` for you, so a new install no longer needs hand-editing. Interactive, or
  `astrax-monitors eDP-1 HDMI-A-1`. Keeps `variables.lua.bak`.
- **`astrax-help`**: every Astrax command with a one-line description, grouped; `astrax-help cursor`
  filters.
- **`astrax-safe on|off|status`**: safe mode in one command. Patched cursor plugin off at the next
  login, `cursor-style normal`, `opti on`; `off` restores exactly what `on` changed (including a
  `disabled` marker that was already there). It only writes files, so it works from a TTY
  (Ctrl+Alt+F3) when Hyprland or Quickshell are broken. It asks first; `-y` skips the question and
  is required without a terminal. `astrax-doctor` flags it when it is on.
- **`astrax-hypr-guard`**: at login, tells you once per Hyprland version when an update left the
  patched cursor plugin out of date. It changes nothing: `plugins.lua` already refuses to load a
  plugin built against other headers, so the stock plugin runs instead of risking the compositor.
  Rebuilding stays manual (`cursor-plugin build`).
- **`astrax-tour`**: five welcome notifications (SUPER, SUPER+I, SUPER+C, `astrax-help`,
  `astrax-doctor`) shown once after install; `astrax-tour --force` shows them again.
- **`astrax-update changelog`** prints what changed since your version; **`astrax-update rollback`**
  runs `astrax-restore` (any extra arguments are passed on).
- **Lyrics blocklist**: put one regular expression per line in `~/.config/astrax/lyrics-blocklist.txt`
  (`#` starts a comment, case-insensitive) to stop lyrics for a player, URL, title or artist; it is
  reloaded when the file changes. `patches/serpantinum-Lyrics.qml-eligible.patch` carries it.
- `tests/check-binds.py` (in CI) fails when a letter/punctuation keybind in the Lua files is missing
  from `binds.json` (SUPER+I) or the other way round.
- README: new "Commands" and "Health check" sections; the Monitors section points at `astrax-monitors`.
- New CI test `tests/test-tools.sh`.
- **Not in this release** (need a live session or can crash the compositor, so they were left out on
  purpose): configurable cursor colors and per-app cursor profiles (C++ plugin), a lyrics-offset hotkey
  and "retry lyrics" outside the Spotify window (Glass Lyrics bundle), and Rollback/Changelog buttons in
  the About page (QML). The CLI equivalents above exist.

## 1.8.1

- **No more invented lyrics for non-songs**: the lyrics lookup (`Lyrics.qml`) now has a `lyricsEligible` check.
  It skips Spotify's DJ narration (a track id that isn't `/track/`, or an artist/title starting with "DJ")
  and browsers playing TikTok, Instagram, Facebook, Twitter/X, Snapchat or Reddit, which used to match an
  unrelated song in another language. `patches/serpantinum-Lyrics.qml-eligible.patch` re-applies it on
  Serpantinum's own file after a Serpantinum update (or run `./install.sh` again).
- **Glass Lyrics: instrumental mode**. If the song title contains "instrumental", "inst.", "karaoke" or
  "backing track", the lyrics fetch is skipped and a "♪ Instrumental" notice is shown (no Discord
  link; hidden in fullscreen like "lyrics not found"), instead of a skeleton and a pointless 404.
- **Glass Lyrics: better word-by-word sync**.
  - A drift auditor checks the lyric clock against the player every 2 seconds and gently corrects
    only a *change* in the gap (stalled source, output-latency shifts, crossfades), so a calibrated
    lead is never fought. Jumps above 400 ms (seeks, track changes) are left to the normal snap.
  - Each word now lights up 50 ms early (it was 0) to match how it is perceived.
  - Per-device audio latency: Bluetooth sits 150-250 ms behind wired audio, so the lead is
    remembered per output device. Nudge it with `,` (earlier) or `.` (later) while lyrics are open
    (10 ms steps, from -200 to 600 ms, default 100 ms); a notification shows the value.
  - `spicetify/glass-lyrics/glass-lyrics.js` is rebuilt and `glass-lyrics.patch` regenerated (still
    on Spicy Lyrics `fcc5f83`). Re-run `spicetify/glass-lyrics/install.sh` to update it.

## 1.8.0

- **Astrax version and updates in Serpantinum's menu**: `SUPER+C` > About shows `Astrax v1.8.0` under
  Serpantinum's version. When a newer GitHub release exists, a card shows **Changelog** and **Update**
  (the same buttons as Serpantinum's update). `Update` opens a terminal, fetches the release tag and
  runs its `./install.sh` (which backs up what it overwrites first).
- **Update notification**: a desktop notification arrives once per new Astrax version (click it to open
  the About page). The check runs a minute after login and every 6 hours.
- New `astrax-update` command (`version`, `check`, `status`, `run`); `install.sh` now records the
  installed version in `~/.local/state/astrax/version`.
- Docs: new README sections explaining that, to update Serpantinum with Astrax installed, you can
  either wait for an Astrax release that ships it, or update it manually with `srp-update` at your own
  risk of breaking or corrupting your setup.
- Patch `patches/serpantinum-AboutTab.qml-astrax.patch` for the About page (re-apply it after a
  Serpantinum update, or run `./install.sh` again). New CI test `tests/test-update.sh`.

## 1.7.0

- **Reactive cursor**: a patched hypr-dynamic-cursors (`plugins/dynamic-cursors`, BSD-3-Clause) draws
  a colored glow around the arrow depending on the cursor type: blue = clickable, white = text, light
  blue = draggable, orange = crosshair, pink = resize, green = copy, red = error / not allowed, half
  blue and half white = alias, every color spinning = loading, purple = anything else.
  - Animations: a continuous light trail, shrink on click, scroll stretch (arrow and light) with a
    spring back, a 320 ms color fade, stretch by speed and rotation with movement.
  - Three styles picked live in Serpantinum's menu (`SUPER+C` > General > Cursor style): Normal
    (classic white, no glow or animations), Astrax and High contrast (an Okabe-Ito based palette),
    with a legend and a switch per animation. Also `cursor-style` from a terminal.
  - Cursor lock: apps can't set their own cursor image, except a hidden cursor and the window
    classes in `~/.config/cursor-allow.txt`.
  - Safety net in `plugins.lua`: the patched plugin only loads at login and only if it was built
    against the installed Hyprland headers; if it crashes in the first 25 s, the next login uses the
    stock plugin. `cursor-plugin check|build` after Hyprland updates. Never hot-reload it.
  - Color is the only cue between cursor types; configurable colors or distinct shapes are future work.
  - New arrow-only cursor theme `Bibata-ArrowBare` (derived from Bibata, GPL-3.0),
    `docs/cursor-test.html` to try every cursor, and `patches/serpantinum-GeneralTab.qml-cursor-style.patch`
    for the menu row (re-apply it after a Serpantinum update, or run `./install.sh` again).
  - The old unofficial trail build (`build-trail.sh`, `mouse trail on|off`, which hot-loaded the
    plugin) is gone: the reactive cursor replaces it.
- **WORT**: the bubbles swell with the bass and the colors brighten with any loud sound (its own small
  cava, `cava.conf`), softer when the palette is mostly white. A focused terminal no longer counts as
  an app: the lava keeps the idle purple palette.
- **Special song modes**: pausing the music turns the special theme off (and the same song is
  re-checked when it resumes), and a mode left on by a restored state file is now cleared too.
- CI checks the reactive cursor after a clean install (built against the installed headers, theme,
  menu row).

## 1.6.1

**Faster song change detection.** The border, the widgets and the lava wallpaper now switch to the
new song's colors in **~2s instead of ~10s**.

- **Quicker confirmation:** a track change is confirmed after 0.12s (was 0.35s), and the burst of
  player events is grouped for 0.05s (was 0.15s).
- **Faster cover download:** the album art is fetched with `curl -4` (~0.3s). `urllib` tried IPv6
  first and took ~5.5s on networks without IPv6; it stays as the fallback.
- **Colors first:** the lyrics lookup (a network request) now runs after the colors are applied, so
  it no longer delays them.
- **Lava wallpaper:** checks for changes every 0.25s (was 1s), waits 0.03s before reading the cover
  (was 0.15s), and fades to the new colors in 0.8s (was 2s).
- `border_colors.py` log lines now start with the time (`HH:MM:SS`), to measure how fast a change
  lands.

## 1.6.0

**Current Serpantinum version: 2.2.12.**

- The installer now pins **Serpantinum 2.2.12** (commit `c72992d`) instead of 2.2.10. Every
  Serpantinum file Astrax overrides was carried over to 2.2.12 with Astrax's changes kept: lock
  screen and `lock.sh`, theme backend, wallpaper engine (with the safe-arguments fix from 1.0.1),
  `Wallpaper.qml` (WORT hooks), lyrics, bar, power actions, widget registry/loader/editor and the
  translations.
- Serpantinum 2.2.12 draws its visualizers (bar cava, the round music widget) with a shared
  single-color `Visualizer`. Astrax now adds the special song mode gradient there, so the bar cava
  and the ring around the music disc take the mode's colors again (left to right, or bottom to top
  on screen for the ring). Its new continuous/wave style works too.
- The round music widget keeps Astrax's cover crossfade on top of Serpantinum 2.2.12's version.
- The bar lyrics module picks its horizontal or vertical face again (`BarModule.qml` passes the
  bar orientation).
- Already on an older Serpantinum? Update with `srp-update`, then run `./install.sh` again to copy
  Astrax's 2.2.12 files, and re-apply `patches/serpantinum-Wallpaper.qml-wort.patch` only if you
  skip the installer. Undo with `astrax-restore`.

## 1.5.0

- **WORT — Wallpaper On Real Time**: a live "lava lamp" wallpaper (Quickshell shader) with up to 7
  colored bubbles. Colors come from the music (the visualizer's palette, or the album art), from the
  focused app's icon when nothing plays, or an idle purple palette; TV Girl mode adds two black
  bubbles. Serpantinum's theme follows the lava colors (except in special song modes). Turn it on by
  picking `lava-live.mp4` in `SUPER+W` > Videos, or with `lava-wallpaper on|off|toggle|status`.
- Serpantinum's `Wallpaper.qml` gets the WORT hooks (start/stop the lava, pause the placeholder
  video, restart it on boot). Since a Serpantinum update overwrites it,
  `patches/serpantinum-Wallpaper.qml-wort.patch` re-applies them.
- CI checks the lava files, the placeholder video and the hooks after a clean install.

## 1.4.0

**Tests.** GitHub Actions now runs three levels on every push (see `tests/`):

1. static checks: shell, Python, Lua and JSON syntax, `shellcheck`, that every script and
   Quickshell config the binds call exists, and no personal data in the repo;
2. `srp-update` / `astrax-restore` against a fake home and a fake Serpantinum (28 checks);
3. a full install on a **clean Arch container**, then checks that Serpantinum is on the pinned
   commit with telemetry off, every dotfile and command is in place, and that a second run works
   and backs up first.

The clean install found three installer bugs, all fixed here. **Installing on plain Arch
(not CachyOS) failed before this release:**

- `zsh-theme-powerlevel10k` only exists in CachyOS/chaotic repos: the installer now takes the AUR
  package on plain Arch, and `.zshrc` loads the theme itself when CachyOS's zsh config isn't there.
- `caelestia-shell` (AUR) depends on `quickshell-git`, which conflicted with the official
  `quickshell` installed first. The installer now lets it pull `quickshell-git` and swaps back to
  the official package Serpantinum needs, like Serpantinum's own installer does.
- New `./install.sh --non-interactive`: safe defaults instead of questions, Serpantinum's
  telemetry off. Serpantinum's final "reboot now?" prompt no longer fails it without a terminal.

## 1.3.0

**Current Serpantinum version: 2.2.10.**

- The installer now pins **Serpantinum 2.2.10** (commit `e2a91af`) instead of `1eec762` (between
  2.2.6 and 2.2.7). Every Serpantinum file Astrax overrides was updated to 2.2.10 with Astrax's
  changes kept: the lock screen, theme backend, cava, widget registry and editor, bar module
  registry, lyrics view, `Main.qml` and the translations.
- The power-off wave moved to `SystemPanelPowerActions.qml`, where Serpantinum 2.2.9+ keeps the
  power buttons. That file also fixes the panel-closed check (upstream points it at an id that
  doesn't exist).
- README shows the current Serpantinum version at the top. The version line was also stuck at 1.0.1.
- Already on an older Serpantinum? Update with `srp-update` (it backs everything up first), then
  run `./install.sh` again to copy Astrax's 2.2.10 files. Undo with `astrax-restore`.

## 1.2.0

> ⚠️ **Updating Serpantinum can break Astrax and you can lose your setup.** Astrax is pinned to one
> Serpantinum commit and replaces some of Serpantinum's source files; a Serpantinum update wipes
> them. Update only with `srp-update`, and undo it with `astrax-restore`.

- **`srp-update`**: asks first, backs up everything a Serpantinum update can touch (Serpantinum's
  files, settings and state, `~/.config/hypr`, `~/.config/quickshell`, `~/scripts`, `~/.local/bin`)
  to `~/astrax-backups/`, checks the backup can be read, then updates Serpantinum to its latest
  version.
- **`astrax-restore`**: puts everything back from the latest backup (or `astrax-restore <file>`;
  `--list` shows them) and returns Serpantinum to the commit it was on.
- README: a warning about updating Serpantinum under Install, plus `SUPER+I` in the keybinds table.

## 1.1.0

- **Bind search** (`SUPER+I`): a centered search menu for every keybind, styled like the
  Astrax launcher (same card, selection bubble and animations, live Serpantinum theme colors).
  Type to filter by key, description or group; a corner selector switches between Serpantinum
  (default), Caelestia and All (`Tab`/`Shift+Tab` or click). The panel shrinks to fit the results
  and scrolls past its max height. Binds live in `~/.config/quickshell/astrax-binds/binds.json`.

## 1.0.1

Fixes from a code review of 1.0.0.

- **Security:** wallpaper file names were pasted into `bash -c` scripts, so a crafted name
  could run commands. They are now passed as arguments.
- **Lock screens:** passwords may contain spaces (Serpantinum lock and the SDDM theme). The space
  that only wakes the lock screen is still not typed.
- **Sleep mode** (`CTRL+SUPER+N`) aborts if the lock screen doesn't engage, instead of freezing apps
  with the session open, and wakes up as soon as any screen turns back on.
- **Lyrics:** the bar lyrics module and the Simple Lyrics widget now ship everything they
  need (the `Lyrics` singleton, `LyricsView`, the bar module registry). Serpantinum is pinned to
  the commit these overrides were tested against (`1eec762`), and overrides that matched upstream
  were dropped.
- **Installer:** the backup is taken before anything is installed and includes existing
  `~/.local/bin` commands. It also asks for a keyboard layout, reports Hyprland plugin failures,
  installs every default app the binds use, and no longer links a `taskbar` command for a
  taskbar it doesn't ship.
- **Monitors:** auto-detected by default, configured in one place (`monitors.lua`). `hz` caps
  come from each screen's own modes or a per-panel limits file, not from the port name.
- **`vm`** records the active shell, reloads the binds for it and rolls back if the new shell fails;
  sleep mode, `mode gaming`, `workspace` and the color daemon follow the active shell.
- **Power button:** a session logind inhibitor keeps logind from powering off behind the wave
  animation; the Caelestia session gets the same bind.
- Clipboard history watcher starts reliably (its `pgrep` guard matched itself).
- Window navigation/moving uses logical monitor sizes (scaled and rotated screens).
- `mode`: skips and reports apps that aren't installed; never closes your apps when the
  replacement can't start.
- Widget pidfiles live in the session runtime dir and are checked against the real process
  before being trusted or killed.
- Brave watcher is opt-in, ignores failed Hyprland queries and never kills an active download.
- Smaller fixes: kitty color reload, `sync-theme.sh` on a fresh system, `word_lyrics.py`
  retries, the obsolete `infinite-desktop.sh` wrapper removed, `mouse trail` build script
  included, leftover Spanish strings translated.

## 1.0.0

First public release.
