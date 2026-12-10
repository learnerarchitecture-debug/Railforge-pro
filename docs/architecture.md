<div align="center">

# 🏗️ Architecture

**How RailForge Pro is put together** — two strict layers: a pure-Ruby engine and a thin
SketchUp glue shell.

<img src="docs/img/badge-version.svg" alt="v2.0.1" width="112">&nbsp;
<img src="docs/img/badge-tests.svg" alt="80/80" width="106">

</div>

---

## 🗺️ The big picture

```
┌────────────────────────────────────────────────────────────────────┐
│ SketchUp                                                           │
│  ┌──────────────┐   JSON pushes     ┌───────────────────────────┐  │
│  │ HtmlDialog   │ ◄──────────────►  │ RailForge::Plugin::App    │  │
│  │ (railforge/ui/*) │  action callbacks │  Controller + engine      │  │
│  └──────────────┘                   └───────────────────────────┘  │
│                                            │   ▲                   │
│  toolbar / menus ─┐                        ▼   │ state pushes      │
│                   ▼              ┌──────────────────┐            │
│        Engine (placement loop) ▸ │ SketchUp API     │            │
│                                  └──────────────────┘            │
└──────────────────┬─────────────────────────────────────────────────┘
                   ▼  calls, passing arrays / numbers / strings only
┌────────────────────────────────────────────────────────────────────┐
│ RailForge::Core   pure Ruby — 100% unit-tested                     │
│   common (V3) · polyline · planner · units · vault · memstore ·    │
│   license                                                          │
└────────────────────────────────────────────────────────────────────┘
```

### 🧱 Why this split?

| Layer | Rule | Payoff |
|:--|:--|:--|
| 🧠 `railforge/core/*` | No `Sketchup` calls. Geometry is plain `[x,y,z]` arrays. | 80 offline tests, portable, reusable in a CLI later |
| 🔌 `railforge/plugin/*` | Owns API objects, dialogs, threads. | SketchUp-specific behavior lives in one place |
| 🖥️ `railforge/ui/*` | Zero external requests (no web fonts, no CDNs). | The dialog opens in a blink |

---

## 📦 Module map

| 📄 File | Responsibility |
|:--|:--|
| `railforge.rb` | Registrar — identity, version, `SketchupExtension` registration |
| 🚪 `main.rb` | Extension entry: ordered engine load, `WAREHOUSE` edition detection |
| 🧮 `core/common.rb` | `V3` vector helpers: add/sub/scale/dot/cross/len/norm/dist/angle, tolerances |
| 📏 `core/units.rb` | Unit modes `auto · mm · cm · m · in · ft · ft-in`: any input → **inches**; format back (ft-in ⇒ nearest 1/16″, reduced fractions) |
| 🌊 `core/polyline.rb` | Perimeter math, arc-length sampling, **smoothed tangent frames**, clamping, duplicate collapse |
| 🗺️ `core/planner.rb` | Edge-ID **chain walking** (straightest continuation at junctions), run splitting at the corner threshold, trim/distribute step layout, bend-slice positions, **corner miter geometry** |
| 🔐 `core/vault.rb` | AES-256-CBC (random IV) + HMAC-SHA256 **encrypt-then-MAC**; HWID-derived key; tamper ⇒ clean `nil` |
| 🧠 `core/memstore.rb` | Typed document store over the vault — license, last settings, presets, recents (cap 8), updater config, UI prefs; merge-aware defaults |
| 🔑 `core/license.rb` | `base64(json{user,email,type[,expires][,hwid]}) · HMAC_hex` validation, expiry check, HWID matching, **same secret as the legacy suite** |
| 🎛️ `plugin/app.rb` | HtmlDialog controller, all action callbacks, selection detection, and the **generation engine** |
| 🖥️ `plugin/hardware.rb` | Machine fingerprint (SHA-256 of Windows `MachineGuid` → 16 hex) + vault seed |
| 🔄 `plugin/updater.rb` | Release feed check (semver), streaming download with progress, install hand-off; omitted from the Warehouse edition |

---

## ⚙️ Generation pipeline

```mermaid
flowchart TB
    UI([🎛️ UI payload]) --> P1
    subgraph P1 [1 · Parse]
        U["📏 Units.parse(heightRaw, unit) → inches"]
    end
    P1 --> P2
    subgraph P2 [2 · Detect]
        S["🧲 collect_edge_pairs(selection) → world coords"] --> C["🗺️ Planner.chain_paths → paths"]
    end
    C --> P3
    subgraph P3 [3 · Split & weld plan]
        R["✂️ split_runs(corner threshold)"] --> K["🔗 corners_between → miter bisectors"]
        R --> SL["🎚️ slice_positions(bend spacing)"]
        R --> ST["🧱 build_steps(trim / distribute)"]
    end
    ST --> P4
    subgraph P4 [4 · Geometry]
        G1["🪧 straight-place modules (local x)"] --> G2["🌊 path-animate to sample frames"]
        G2 --> G3["🪚 per-frame slice projections + miter corners"]
        G3 --> G4["🏗️ plumb / slope posts"]
    end
    G4 --> P5
    subgraph P5 [5 · Commit]
        M["📦 master group 'RailForge Pro' inside one undoable operation"]
    end
```

Every phase reports progress with `progress(pct, msg)` → `rfProgress` → the UI bar.

### 🧭 Chain walking — the algorithm behind clean paths

1. Edges are keyed by **rounded endpoint coordinates** (`[x,y,z].round(4)`).
2. Following a chain at a junction continues through the **straightest** turn
   (smallest bend angle) — an L / T pattern splits into stable, flow-first paths.
3. Edge orientation never matters; a path whose ends share a key is a **loop**.

### 🔗 Miter welding — how joints get smooth

At each split, `corners_between` returns the shared vertex, in/out directions and the
**bisector** (normalized sum of directions; perpendicular fallback near 180°). The engine
maps each affected vertex pair onto that bisector plane so both modules meet in one
continuous surface — the "welded" look.

---

## 🔐 Encryption at rest

```mermaid
flowchart LR
    A[plaintext] --> B[AES-256-CBC<br>+ random IV]
    B --> C[ciphertext]
    A2[plaintext structure] --> D[HMAC-SHA256 over IV‖ct]
    B --> D
    D --> E[blob = version‖iv‖ct‖mac]
    B -.key.-> K[🧬 KDF = SHA256<br>"railforge|vault|" + HWID]
    K -.-> B
```

- **Encrypt-then-MAC**: the MAC is verified *before* decoding — a tampered,
  corrupted, or moved file returns a clean `nil` and the store rebuilds defaults.
- **Two sealed slots**: `license` (participates in legacy import) and `mem`
  (every memory feature).

---

## 🧠 Memory store keys

| Key | Shape |
|:--|:--|
| `license` | `{email, key, hwid, activated}` |
| `last_settings` | the Generator snapshot + `savedAt` |
| `presets` | `{ "name" → settings }` |
| `recents` | last 8 component paths |
| `updater` | `{repo, auto}` |
| `ui` | `{tab, remember, …}` |

Missing or corrupt entries fall back to `DEFAULT_MEM`; unknown shapes are normalized.

---

## 🎛️ Dialog ⇄ Ruby contract

| Direction | Channels |
|:--|:--|
| **Ruby → JS** (`push_js`) | `setVersion` · `setHardwareId` · `setActivationUrl` · `setAutoUnits` · `setMemoryState` · `setLicenseStatus` · `setComponentPath` · `setComponentInfo` · `setUpdaterConfig` · `setUpdaterState` · `rfProgress` · `openUpdates` |
| **JS → Ruby** (action callbacks) | `ready` · `browse_component` · `comp_info` · `detect_selection` · `generate_railing` · `prepare_component` · `ui_tab` · `set_ui` · `save_preset` · `delete_preset` · `clear_recents` · `on_activation_success` · `on_activation_offline_fallback` · `deactivate_license` · `save_updater_config` · `updater_start` · `updater_install` · `updater_poll` · `open_release_page` · `open_log` |

> 📌 SketchUp ≥ 2021 returns callback results as JS promises; older builds fall back to
> state pushes — the JS handles both.

---

## 🔄 Updater state machine

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> checking : 🔎 Check / auto-check
    checking --> idle : same version ✅ / found 🔔
    idle --> downloading : ⬇️ found (auto or manual)
    checking --> downloading
    downloading --> ready : bytes complete 📦
    downloading --> error : network ✖
    checking --> error
    ready --> installing : 👤 Install press
    installing --> installed : 🎉 restart if asked
    installing --> error
    error --> idle
```

- Network runs on a **worker thread**; SketchUp API is touched only on the **main thread**.
- The UI polls `updater_poll` every 700 ms while the Account tab is visible.

---

<div align="center">

**RailForge Pro** · developed by Ayush Gupta — Archinsights Studios
[channel](../README.md) 👈 back to README

</div>
