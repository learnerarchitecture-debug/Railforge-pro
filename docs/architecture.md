# Architecture

RailForge Pro is a two-layer design: a **pure-Ruby core** with zero SketchUp dependency
(100% unit-tested, plain `[x,y,z]` arrays as its geometry vocabulary), and a thin
**SketchUp plugin layer** that owns all API objects, dialogs and toolbars.

```
┌────────────────────────────────────────────────────────────────────┐
│ SketchUp                                                           │
│  ┌──────────────┐   JSON pushes     ┌───────────────────────────┐  │
│  │ HtmlDialog   │ ◄──────────────►  │ RailForge::Plugin::App    │  │
│  │ (ui/*)       │  action callbacks │  Controller               │  │
│  └──────────────┘                   └───────────────────────────┘  │
│                                            │   ▲                   │
│  toolbar / menus ─┐                        ▼   │ state pushes      │
│                   ▼              ┌──────────────────┐            │
│        Engine (placement loop) ▸ │ SketchUp API     │            │
│                                  └──────────────────┘            │
└──────────────────┬─────────────────────────────────────────────────┘
                   ▼  calls, passing arrays / numbers / strings only
┌────────────────────────────────────────────────────────────────────┐
│ RailForge::Core   pure Ruby, tested                                │
│   common.le (V3) · polyline (Polyline) · planner (Planner)         │
│   units (Units) · vault (Vault) · memstore (MemStore)              │
│   license (Licenses)                                               │
└────────────────────────────────────────────────────────────────────┘
```

## Module map

| File | Responsibility |
|---|---|
| `railforge.rb` | Entry point. Version constants, ordered load, menu/toolbar registration. |
| `core/common.rb` | `V3` vector helpers (add/sub/scale/dot/cross/len/norm/dist/angle), tolerance constants. |
| `core/units.rb` | Unit modes `auto, mm, cm, m, in, ft, ftin`: parse any input → inches; format inches → display (ft-in to nearest 1/16, reduced fractions). |
| `core/polyline.rb` | Closed/open polyline, perimeter math, smoothed tangent frames, arc-length sampling, clamping. |
| `core/planner.rb` | Edge-chain walking (edge-ID graph, straightest continuation), run splitting at corner threshold, trim/distribute step layout, bend-slice positions, corner miter geometry (`corners_between`). |
| `core/vault.rb` | Encrypt-then-MAC sealed storage: AES-256-CBC (random IV) + HMAC-SHA256 over IV‖ciphertext, HWID-derived key, tamper → `nil` (never raise). |
| `core/memstore.rb` | Typed document store over the vault: license, last settings, presets, recents (cap 8), updater config, UI prefs; merge-aware defaults for corrupted/new fields. |
| `core/license.rb` | Signature scheme `base64(json{user,email,type[,expires][,hwid]}).hmac_hex`, expiry check, HWID matching (case-insensitive), same secret as the legacy suite. |
| `plugin/app.rb` | The Controller: HtmlDialog lifecycle, all action callbacks, path detection from the current selection, the generation engine (translate-place → path-animate), prepare-tool. |
| `plugin/hardware.rb` | HWID (SHA256 of Windows `MachineGuid`, 16 hex chars — legacy-compatible) and `vault_seed`. |
| `plugin/updater.rb` | Release feed check (semver), streaming download with progress, install hand-off. |

## Why a pure core?

- **Testability** — the engine was validated by 72 pure-Ruby tests before it ever
  touched a SketchUp session (`tests/run_tests.rb`).
- **Speed** — the hot loops never allocate `Geom::` objects; they work on contiguous
  arrays and return small numbers-of-objects to SketchUp.
- **Portability** — the same math can drive a CLI batch generator later if needed.

## Data flow of a generation

```
UI payloads (JS object)
  → generate_railing(data)
      1. parse dimensions      Units.parse(heightRaw, unit_mode)           → inches
      2. detect selection      collect_edge_pairs(selection)               → world coords
                               Planner.chain_paths(pairs)                 → paths
      3. split runs            Planner.split_runs(pts, corner_threshold)
                               weld-enabled corners = Planner.corners_between(runs)
      4. plan modules          Planner.build_steps(per run, mode, scale)
                               Planner.slice_positions(per run, bend spacing)
      5. geometry              straight-place every module (local x run)  → group step
                               path-animate to sample frames (rot+pos)    → step
                               per-frame slice projetions                         step
                               plumb/slope posts + miter corners          step
      6. commit                master group "RailForge Pro" (undoable operation)
```

Each big phase emits progress (`progress(pct, msg)` → `rfProgress` push to the dialog).

### Coordinate-key chain walking

Edges are keyed by rounded endpoint coordinates (`[x,y,z].map { |v| v.round(4) }`).
A degree-2 junction continues through the **straightest** continuation (smallest turn
angle), which lets an L-/T-pattern split into stable flow-first paths. Edge orientation
is irrelevant; a same-key closing closure is reported as a loop.

### Miter corners

For consecutive runs that meet within tolerance, `corners_between` returns the shared
vertex, in/out directions and the corner **miter** (normalized bisector; perpendicular
fallback for near-180° junctions). The plugin maps each affected vertex pair onto the
bisector plane — the two modules meet in a continuous smooth welded surface.

### Slicing

`slice_positions` lays interior cut planes at `bend_spacing` (default 6", clamp 1–48"),
never closer than a small epsilon to module ends; the count is capped to protect very
long runs. The engine welds coincident cut faces per bend angle, so bends are solid.

## Encryption

```
plaintext ──► AES-256-CBC(random IV) ──► ct;  mac = HMAC-SHA256(Kmac, IV‖ct)
blob = version‖iv‖ct‖mac            key = KDF(SHA256("railforge|vault|" + HWID))
```

- Encrypt-then-MAC: MAC verified *before* decryption; any tamper/mismatch/corruption
  or migrating file returns a clean `nil` and the store rebuilds defaults.
- Slots: `license` (also legacy-migrated) and `mem` (memory features).

## Memory store keys

`license` · `last_settings` · `presets{name → settings}` · `recents[]` (cap 8) ·
`updater{repo, auto}` · `ui{tab, remember, ...}`. Every accessor falls back to
`DEFAULT_MEM` on missing/corrupt entries and normalizes unknown shape.

## Callback contract (dialog ⇄ Ruby)

**Ruby → JS (`push_js`)**: `setVersion`, `setHardwareId`, `setActivationUrl`,
`setAutoUnits`, `setMemoryState`, `setLicenseStatus`, `setComponentPath`,
`setComponentInfo`, `setUpdaterConfig`, `setUpdaterState`, `rfProgress`, `openUpdates`.
Payloads are JSON-safe hashes; JS side uses the exact same camelCase keys.

**JS → Ruby (`add_action_callback`)**: `ready`, `browse_component`, `comp_info`,
`detect_selection`, `generate_railing`, `prepare_component`, `ui_tab`, `set_ui`,
`save_preset`, `delete_preset`, `clear_recents`,
`on_activation_success`, `on_activation_offline_fallback`, `deactivate_license`,
`save_updater_config`, `updater_start`, `updater_install`, `updater_poll`,
`open_release_page`, `open_log`.

SketchUp ≥ 2021 returns callback results as JS promises; older builds fall back to
state pushes (the JS side handles both).

## Updater state machine

```
idle → checking ─┬─► idle ("up to date" | "update found")
                 ├─► downloading (pct/bytes ticks) ─► ready
                 └─► error (message)
ready → installing (main thread Sketchup.install_from_file) → installed / error
```

Network runs on a worker thread; SketchUp API is touched only on the main thread.
The UI polls `updater_poll` every 700 ms while the Account tab is visible.

## Icon + asset pipeline

`tools/make_icons.mjs` draws both toolbar glyphs programmatically (SDF strokes,
8–12× supersampling, cyan→violet gradient) and writes real PNGs via `node:zlib`,
no dependencies. `assets/*.svg` are the same designs for SketchUp builds that
prefer SVG toolbar icons. `railforge.rb`'s `VERSION` is the single version source
for menus, dialog, and updater semver checks.
