<div align="center">

# 📜 Changelog

All notable changes to **RailForge Pro** are documented here.
This project adheres to [Semantic Versioning](https://semver.org/) (MAJOR.MINOR.PATCH).

<img src="docs/img/badge-version.svg" alt="v2.0.1" width="112">

</div>

---

## [2.0.1] — 2026-12-10

Stability and compatibility release: real-SketchUp 2024 fixes, a proper extension
registrar, and a fully event-driven UI.

### Added
- **Extension registrar** (`railforge.rb` + `railforge/main.rb`): RailForge now
  appears in SketchUp's Extension Manager and loads through `SketchupExtension`.
- **Closed-loop welding**: the last/first run of a closed path now gets the same
  mitered corner as every other joint.
- **Push-based UI events**: path stats, generation results, preset saves, license
  and updater state are pushed to JavaScript instead of relying on callback returns.
- **Updater re-entrancy guard**: starting a check while one is already running is safe.
- **Dual build targets**: `tools/build_rbz.ps1` produces the direct/GitHub installer
  with the self-updater; `-Warehouse` produces an EW-compliant package with the
  updater omitted (EW forbids third-party self-updaters).

### Fixed
- Recursive explode now reclassifies every descendant, so posts and pickets nested
  inside a railing module stay rigid instead of being warped.
- Rail-group detection uses transformed run-axis extents, so sideways-authored and
  rotated components classify correctly.
- Trim mode cuts the overhanging tail recursively (including nested rail geometry)
  and keeps the cut-plane end caps, so railings stop exactly at the path end.
- `intersect_with` now receives the cut group's entity list (SketchUp 2024 API).
- Polyline sampling uses binary search for non-monotonic distances; bends no longer
  stretch or stutter.
- Saving a preset on a fresh store no longer mutates frozen default hashes.
- Preset JSON payloads and `auto` unit values are validated end-to-end.
- Model units resolve correctly from SketchUp's `LengthFormat`/`LengthUnit` quirk.
- Updater: slash-safe `latest_url`, redirect-following downloads, partial-file
  cleanup, versioned temp files, stale-state reset, default-repo fallback, repo
  sanitization, and a lock-free re-entrant start.
- Auto-install now uses `Sketchup.install_from_archive` (with a one-argument
  fallback for older builds) and handles a cancelled install without raising.
- Package layout now has exactly the two top-level items Extension Warehouse
  requires: `railforge.rb` + `railforge/` (UI and icons moved inside).
- `start_operation` calls no longer pass the removed transparent argument.

### Compatibility
- Every key issued for v2.0.0 — and every legacy Archinsights suite key — keeps
  validating unchanged: same HMAC secret and payload format.
- 80 pure-Ruby tests pass.

---

## [2.0.0] — 2026-11-05

The complete rebuild. RailForge Pro replaces **Archinsights Railing Suite** (v1.x).
The original product remains as-is for reference; RailForge Pro is the supported line.

### Added
- **New UI.** Three-tab dialog (Generator / Memory / Account) on a dark CAD theme —
  inline SVG icons, no web fonts, no external requests: opens in a blink.
- **License gate** with machine-code display and copy, online + offline activation.
- **Unit section** with every imperial and metric mode: `auto`, `mm`, `cm`, `m`, `in`,
  decimal `ft` and `ft-in`. Explicit suffixes in input always override the dropdown
  (`40cm`, `1.2m`, `2 3/4`, `3'-6 1/2"`, `6'`, comma decimals). Feet-inches display is
  exact to the nearest 1/16" with reduced fractions.
- **Smooth curves.** Constant-bandwidth polyline smoothing with clamped tangents;
  interior vertices get a bisector tangent field, unit-length everywhere, degenerate
  and duplicate-point safe.
- **Welded corner joints.** Edge-ID chain walking with straightest-continuation
  junction handling; corner bisector miter projection welds the two adjacent modules
  into a smooth, solid joint (24 in blend zone; disable with *Weld corners* off).
- **Adjustable bend resolution** — presets 1 in / 2 in / 3 in / 6 in / 12 in or any
  custom spacing 1–48 in (default 6 in, caps protect huge paths).
- **Corner angle threshold** (default 30°) to decide real corners vs. smoothing.
- **Plumb or slope-following posts**, twist along path (deg), lateral and vertical
  offsets, trim/distribute end behavior, lock-aspect scaling.
- **Encrypted storage** (`RailForge::Core::Vault`): AES-256-CBC + HMAC-SHA256
  encrypt-then-MAC, random IV per write, HWID-bound key. Two sealed slots: `license`,
  `mem`. Corrupt/tampered/moved files fall back to defaults — never crash.
- **Memory feature**: last-used settings restore (with a privacy toggle), named
  presets, recent components (capped at 8), remembered UI preferences.
- **Automatic updates**: silent background release check, progress-tracked download
  into the SketchUp temp dir, install through `Sketchup.install_from_archive` on the
  main thread. Menus: `RailForge Pro → Check for Updates`.
- **Legacy license migration**: plaintext suite licenses are imported into the vault
  and blanked from the old registry namespace on first run.
- **Toolbar redesign**: new gradient steel icons (cyan→violet) in 16/24 px + SVG.
- **Test suite**: 72 pure-Ruby tests over the unmodified engine (units, polyline,
  planner, vault, memory, license, updater) — runnable without SketchUp.
- **Tooling**: `tools/build_rbz.ps1` (forward-slash zip entries, verified output),
  `tools/make_icons.mjs` (reproducible icon rasterizer), rebranded offline
  `license_generator.html` with optional machine-code pre-lock.

### Changed
- Extension namespace, menu, toolbar and dialog all rebranded to *RailForge Pro*.
- Generation engine now builds from connected **edge chains** with junction-aware
  splitting instead of raw selection arrays, so L-junctions, T-junctions and loops
  behave predictably.
- Per-model unit resolution reads the model's `UnitsOptions` when `auto` is selected.

### Compatibility
- License keys generated by the *archinsights* suite **validate unchanged** (the same
  HMAC secret and payload format are used).
- Keys carrying a machine-code lock keep working; same 16-char hex HWID format.
- Settings from the old product are not imported except the license (which migrates).

---

## [1.x] — Archinsights Railing Suite

Historical releases of the original single-file plugin (`archinsights_railing/main.rb`).
See the original distribution for its notes.
