# Zap Studio

A desktop app drawn by Lyn: [`studio/`](../studio/). Its window, input, text and pictures come from Lyn's
own `std/gui`, `std/ui` and `lyn gui`.

```
Zap Studio
    |  TCP, one JSON line per message        other databases: studio/lattice.sh
    v
latticed :17540  (Lyn-DB)
```

```bash
lyn --eval studio/start.lyn      # a window
./scripts/zap_studio_smoke.sh    # without one; needs Lyn-DB
```

The terminal version (`app/`, 2.x) and the Tauri one (`desktop/`) were removed. They are in the history of this
repo: `git log -- app desktop`.
