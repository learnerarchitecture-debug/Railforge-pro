# RailForge Pro

**RailForge Pro** is a SketchUp extension that generates architectural railings along any
path — walls, balconies, stair strings, curved decks — from a reusable railing component
model. Built by **Archinsights Studios** (developer: **Ayush Gupta**), it is the successor
of *Archinsights Railing Suite*, rebuilt on a cleaner, faster, testable engine.

- Works in **SketchUp 2019 → 2025** (Windows & macOS)
- **Smooth curves and welded corner joints** — tangent-blended frames, miter-forged corners
- **Every unit system** — mm, cm, m, inches, decimal feet, feet + inches (to nearest 1/16")
- **Encrypted everything** — license and settings sealed with AES-256-CBC + HMAC-SHA256
- **Memory** — restores your last settings, named presets, recent component list
- **Auto-updates** — checks GitHub releases in the background and installs one click
- Existing **Archinsights Railing Suite license keys keep working** — they migrate automatically

---

## Install

### From the Extension Warehouse
1. Open `Extensions → Extension Warehouse` inside SketchUp.
2. Search **RailForge Pro** and click **Install**.

### From an .rbz file
1. Download `railforge.rbz`.
2. `Extensions → Extension Manager → Install Extension` and pick the file.
3. Restart SketchUp if prompted. Two toolbar buttons appear:
   - **RailForge Pro** — opens the generator dialog
   - **Prepare Railing Component** — prepares the open model for use as a module

### Menus
` Extensions → RailForge Pro → Open RailForge Pro / Prepare Railing Component / Check for Updates`

---

## Quick start

1. Draw (or select) any connected run of edges: straight, curved, or stairs.
2. Open RailForge Pro **→ Generator tab → Detect** — path stats appear (edges, lengths, loops).
3. Pick your **railing component** (.skp) — press *Prepare Component* first if your railing
   isn't prepared yet (groups posts, leaves rails loose, aligns the origin).
4. Enter the rail height in any unit (`900`, `90 cm`, `0.9 m`, `36` in, `3'-6"`), choose the
   unit from the **unit selector**, or leave **Auto · model**.
5. Press **Generate Railing**.

### Advanced engine options (Generator ▸ Advanced Engine)

| Option | Default | What it does |
|---|---|---|
| Bend resolution | `6 in` | Slice spacing for bending modules along curves (1" ultra-fine → custom 1–48") |
| Corner angle threshold | `30°` | Turns sharper than this are treated as true corners |
| Weld & miter corners | on | Slices the two adjacent modules and re-glues them along the corner bisector — smooth, solid joints |
| Posts plumb-vertical | on | Posts stay vertical on slopes/stairs; off follows the slope |
| Twist along path | `0°` | Spirals the module profile along the path |
| Lateral / vertical offset | `0` | Shifts modules relative to the path |
| End segment | `Trim` | `Trim` cuts the last module to fit; `Distribute` stretches modules evenly |
| Lock aspect ratio | on | Keeps the module proportional while resizing |

---

## Units (Generator)

The **unit selector** sets how plain numbers are interpreted:

| Choice | Input `4` means | Display style |
|---|---|---|
| `Auto · model` | whatever the model uses | follows model |
| `mm` | millimeters | `900 mm` |
| `cm` | centimeters | `90 cm` |
| `m` | meters | `0.9 m` |
| `in` | inches | `36 in` |
| `ft` | decimal feet | `3.0 ft` |
| `ft-in` | feet + inches | `3'-6"` (nearest 1/16") |

A number with an **explicit suffix always wins** over the dropdown:
`40cm`, `1.2m`, `3.5in`, `6'`, `3'-6 1/2"`, `12 mm`, mixed fractions `4 5/8`, comma decimals
`0,9 m` — all accepted (with or without the metric/imperial quotes).

---

## License & activation

RailForge Pro is licensed per seat. Two activation modes:

1. **Online (default)** — enter the email + license key and press *Activate*, or
2. **Offline** — paste the key; it is verified locally against its cryptographic signature.

Your **Machine Code** (shown on the activation screen) can optionally be pre-locked into the
key by your seller. Otherwise the key binds to the first PC that activates it.

### If you already have an Archinsights Railing Suite license
Nothing to do: on first run the old stored license is **found, migrated into the encrypted
vault, and cleared from the old location**. Your key, your PC lock, your expiry — preserved.

> All license and settings data is stored **encrypted** (AES-256-CBC, HMAC-SHA256
> encrypt-then-MAC) with a key derived from your machine fingerprint. Reading the file on
> another PC (or a tampered file) yields nothing.

### Deactivate
`Account tab → Deactivate this PC` — removes the key from this machine so you can move it.

---

## Memory (Memory tab)

- **Restore last used settings on open** — restores the complete Generator state,
  including the component path (toggle it off for privacy or shared workstations)
- **Presets** — name and snapshot the current Generator settings; reload any time
- **Recent components** — last 8 .skp files, one click to re-select

## Updates (Account tab)

- **Check** — queries the release feed for a newer version
- **Download** — streams the official .rbz into a temp folder
- **Install** — hands the file to SketchUp's Extension manager (restart if asked)
- *Download automatically* — background silent check + pre-download, still requires
  one click on **Install**

---

## For developers

```text
railforge/
├── railforge.rb              # entry point (loads core + plugin)
├── railforge/core/           # PURE Ruby — no SketchUp dependency, fully unit-tested
│   ├── common.rb             #   V3 vector math
│   ├── polyline.rb           #   smoothing, tangents, sampling
│   ├── planner.rb            #   chain walking, run splitting, steps, slices, corners
│   ├── units.rb              #   parsing/formatting for all 7 unit modes
│   ├── vault.rb              #   AES-256-CBC + HMAC-SHA256 sealed storage
│   ├── memstore.rb           #   settings / presets / recents / prefs
│   └── license.rb            #   HMAC license validation (compatible with legacy keys)
├── railforge/plugin/         # SketchUp glue
│   ├── app.rb                #   HtmlDialog controller + generation engine
│   ├── hardware.rb           #   hardware fingerprint / vault seed
│   └── updater.rb            #   release feed, download, install
├── ui/                       # index.html + style.css + app.js (no external requests)
├── assets/                   # toolbar icons (PNG 16/24 + SVG)
├── tests/                    # 72 test cases — pure-Ruby, no SketchUp needed
├── tools/
│   ├── make_icons.mjs        # regenerates the toolbar PNGs (node tools/make_icons.mjs)
│   ├── build_rbz.ps1         # builds dist/railforge.rbz
│   └── license_generator.html# offline seller tool (key generation)
└── docs/                     # architecture, testing, publishing, warehouse guides
```

### Build the .rbz

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1
# → dist/railforge.rbz
```

### Run the test suite

```powershell
ruby tests\run_tests.rb        # 72 passing tests, no SketchUp required
```

Detailed guides live in [`docs/`](docs/).

---

RailForge Pro · v2.0.0 · developed by **Ayush Gupta** — Archinsights Studios
