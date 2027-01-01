# Terminal widgets

Three widgets that live in their own kitty windows (no bar, solid black, no rounded corners). They need
`kitty`, `python3` with `numpy` and `Pillow` (Gengar) and, for the oscilloscope, `parec` (PipeWire/PulseAudio).

| Widget | Run | What it is |
|---|---|---|
| Oscilloscope | `terminal-widgets/run-oscope.sh --source monitor` | Braille waveform that reacts to what the system plays. `--source` omitted = synthetic demo. |
| Gargantua | `terminal-widgets/gargantua/run-gargantua.sh` | The Interstellar black hole as animated ASCII, in the same purples as the other widgets, with a `Now playing: title - artist 0:30 [---o   ] 1:10` row at the bottom while a player is running. It is ray traced (Schwarzschild null geodesics, thin disk, photon ring, lensed stars), nothing is downloaded. |
| Rotating mascot + fastfetch | `terminal-widgets/gengar/run-gengar.sh` | A 3D model turning slowly as ASCII, with `fastfetch` (no logo) on the right. See below: you supply the model. |

**Lyrics in Gargantua.** When the playing song has synced lyrics the widget shows only the word being sung, big, in
the oscilloscope's purple, drawn with solid block characters, and the black hole comes back when there are none (or the player is paused for over 6 s). With
word-by-word lyrics the word appears as it is sung; with syllable-by-syllable lyrics (Liner) it builds up
(`Ho` -> `Hola`); line-synced lyrics get an estimated word split. It is read-only like the island's lyrics list:
the player comes from MPRIS over D-Bus (`python-dbus`) and the lines from the optional iPhone/island pack's
`~/.local/lib/iphone-notifications/island-lyrics.py` (Serpantinum's lyrics cache, spicy/liner bridges). Without
either it simply stays a black hole; `--no-lyrics` turns it off.

Gargantua and the mascot widget fit their font size to the window (`kitten @ set-font-size`, so kitty is
started with `allow_remote_control=yes` by the run scripts; `--no-autofit` keeps a fixed size).

## The mascot widget needs your own model

Frames are not shipped (the 3D model of the original is third-party fan art). Render your own turntable
with Blender (headless) from any `.glb`, then run the widget:

```bash
blender --factory-startup -b -P terminal-widgets/gengar/render_frames.py -- \
    --glb /path/to/model.glb --out terminal-widgets/gengar/frames-ascii \
    --frames 120 --res 256 --samples 16 --start 32 --look ascii
terminal-widgets/gengar/run-gengar.sh
```

If you reuse a model from Sketchfab or similar, keep its license and credit the author.

## Placing them (Hyprland, Lua config)

A window rule keeps each one where you want it. Example for a laptop panel called `eDP-1`
(adjust `move` and `size`; each class is `astrax-oscope`, `astrax-gargantua`, `astrax-gengar`):

```lua
hl.window_rule({ match = { class = "^(astrax-gargantua)$" }, float = true, monitor = "eDP-1",
    move = { "0", "0" }, size = { 763, 456 }, decorate = false, rounding = 0,
    opacity = "1.0 override 1.0 override" })
```

To start them at login, add to `autostart.lua`, e.g.:

```lua
hl.exec_cmd([[sh -c 'sleep 6; pgrep -f "[k]itty --class astrax-oscope" >/dev/null || setsid -f "$HOME/Astrax/terminal-widgets/run-oscope.sh" --source monitor']])
```

## Groups: a combo of widgets that moves like one window

`terminal-widgets/groups.json` lists the combos: `{"tw1": ["astrax-oscope", "astrax-gengar", "astrax-gargantua"]}`. With the
optional Infinite Canvas turned on, `SUPER+arrows` treats every group as ONE window: the canvas centres the whole box (all its
members together) and the next arrow goes on to the neighbour, exactly as it does between normal windows. Add `tw2`,
`tw3`... with the window classes of their widgets and give each one its own place on the canvas with window rules.

## One window per combo

`run-tw1.sh` and `run-tw2.sh` open a whole combo in a single kitty window, split by `slide` (tmux underneath): no seams,
shadows or gaps between the widgets. Needs `tmux`.

| Script | Panes | Window class |
|---|---|---|
| `terminal-widgets/run-tw1.sh` | Gargantua and the mascot on top, oscilloscope below | `astrax-oscope` |
| `terminal-widgets/run-tw2.sh` | mascot and `lavat` on top, `cava` and oscilloscope below | `astrax-tw2-combo` |

Give each class one window rule. `t-widgets reset` starts these two. `ASTRAX_TW_OPACITY` sets the background opacity
(0.75 by default) and `ASTRAX_TW_FONT` the font size. The reason a combo window closed is logged in
`~/.cache/astrax-tw-tw1.log` (or `-tw2.log`).

## tw2: a second combo, below tw1

| Where | Widget | Run |
|---|---|---|
| top left | rotating mascot + fastfetch (a second copy, class `astrax-tw2-gengar`) | `ASTRAX_TW_CLASS=astrax-tw2-gengar terminal-widgets/gengar/run-gengar.sh` |
| top right | `lavat` lava lamp in the oscilloscope's purples | `terminal-widgets/tw2/run-lavat.sh` |
| bottom left | `cava` spectrum bars, same purple stops (`tw2/cava.conf`) | `terminal-widgets/tw2/run-cava.sh` |
| bottom right | the oscilloscope again (class `astrax-tw2-wave`) | `ASTRAX_TW_CLASS=astrax-tw2-wave terminal-widgets/run-oscope.sh --source monitor` |

Needs `cava` and `lavat` installed. They sit below tw1 on the same screen (give each class a window rule like tw1's), and
`t-widgets reset` starts the missing ones and puts them in place (windows placed off the screen need that second step,
because Hyprland clamps a rule's `move` to the monitor). Every widget redraws all the time, so a whole combo costs CPU even when it is off-screen.

### Only the combo you are looking at runs

`t-widgets watch` checks about once a second which groups (`groups.json`) are inside the part of the screen you can see
and pauses the others (SIGSTOP on the window and everything below it), then resumes them when you pan back. That way tw1 and tw2
never use CPU at the same time. If the watcher stops for any reason it resumes everything first, and `t-widgets resume`
does the same by hand. One instance only (a lock file). Start it from your autostart, e.g.
`setsid -f ~/scripts/t-widgets.sh watch`.

### tw2 on the HDMI screen (on request)

`t-widgets hdmi` opens the same four widgets as a 2x2 grid of 960x540 cells that fills a 1920x1080 screen (classes
`astrax-tw2h-*`, rules for monitor `HDMI-A-1`). It is never started by autostart or by `t-widgets reset`;
`t-widgets hdmi close` closes it. Adjust the size/position in the `astrax-tw2h-*` window rules for another screen.

The watcher also pauses a combo when it is on another workspace than the one its screen shows, or when an app window
above it hides it (a fullscreen window, or a floating one covering at least 85% of every widget), and resumes it as soon as
you can see it again. It also puts a widget back when Hyprland squeezes it out of place: panning moves every widget by
the same amount, so one whose offset differs from the others (or from the last good layout) is moved back after 3 ticks in a
row. It never touches the focused window or the on-request `tw2h` widgets; start it as `t-widgets watch nofix` to turn the
repair off.

