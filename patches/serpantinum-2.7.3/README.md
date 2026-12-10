# Serpantinum 2.7.3 performance patches

Astrax pins Serpantinum 2.4.2, but these two patches target **2.7.3** (the version the author runs). They make the shell
spend less CPU and are meant to look exactly the same. Apply them from the root of a 2.7.3 install (never edit in place
if your files are hardlinked to the store: copy, patch, then `mv` over the original). A Serpantinum update overwrites them.

```bash
cd ~/.local/share/serpantinum/versions/<2.7.3-...>
patch -p1 < /path/to/Astrax/patches/serpantinum-2.7.3/serpantinum-Lyrics.qml-opti-bridge-fileview.patch
patch -p1 < /path/to/Astrax/patches/serpantinum-2.7.3/serpantinum-Visualizer.qml-opti-uploads.patch
```

- `Lyrics.qml`: reads the spicy/liner bridge files with `FileView` (inotify) instead of spawning `bash -c cat` every 400 ms
  and 1.5 s (~190 processes per minute). Timers and the text they process are unchanged.
- `Visualizer.qml`: only uploads the uniform arrays that changed; the per-frame `currentLevels` copy runs only when the
  Christmas decoration (its only reader) is on.

Verified on 2.7.3 with recorded spectrum data and a mocked bridge: 0 differences. Not tested on 2.4.2 (the
`Visualizer.qml` patch does not apply there).
