<div align="center">

<img src="docs/img/banner.svg" alt="RailForge Pro — Architectural Railing Generator for SketchUp" width="100%">

**RailForge Pro** · Architectural Railing Generator for SketchUp
Developed by **Ayush Gupta** — Archinsights Studios

<br>

<img src="docs/img/badge-version.svg" alt="version v2.0.1" width="112">&nbsp;
<img src="docs/img/badge-tests.svg" alt="tests 80 / 80 passing" width="106">&nbsp;
<img src="docs/img/badge-units.svg" alt="units 7 modes" width="106">&nbsp;
<img src="docs/img/badge-encryption.svg" alt="encryption AES-256 + HMAC" width="140">

<br>

[`Architecture`](docs/architecture.md) · [`Testing`](docs/testing.md) · [`Publishing & Updates`](docs/publishing-and-updates.md) · [`Warehouse`](docs/extension-warehouse.md) · [`Changelog`](CHANGELOG.md) · [`License`](LICENSE.md)

</div>

---

## 🤔 Why RailForge Pro

Pick any connected run of edges — straight, curved, up stairs, around a balcony — and
RailForge Pro flows a reusable railing component along it, then **forges smooth welded
corner joints automatically**. It is the complete rebuild of *Archinsights Railing Suite*:
faster engine, richer UI, every unit system, and encrypted everything.

| 🧩 | Feature | What you get |
|:--:|:---|:---|
| 📐 | **Every unit system** | `mm · cm · m · in · ft · ft-in` + model-Auto — parse `3'-6 1/2"`, `40cm`, `1,2 m`, fractions, suffix overrides |
| 🌊 | **Smooth curves** | Constant-bandwidth tangent blending with adjustable bend resolution (1″–48″) |
| 🔗 | **Welded corners** | Bisector-miter slices re-glue adjoining modules into solid, seamless joints |
| 🧠 | **Memory** | Restores last settings, named presets, recent components — all encrypted |
| 🔐 | **Encrypted storage** | AES-256-CBC + HMAC-SHA256 (encrypt-then-MAC) bound to your PC fingerprint |
| 🔄 | **Auto-updates** | Background release check → download → one-click install (direct/GitHub build; EW handles its own updates) |
| 🔑 | **Legacy keys work** | Suite v1.x licenses migrate automatically — same signature secret |

---

## 🖼️ Screenshots

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/img/02-generator.png" alt="Generator tab" width="100%"><br>
      <sub><b>🧭 Generator</b> — detect the path, pick a component, set any unit system, forge</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/img/03-advanced-engine.png" alt="Advanced engine controls" width="100%"><br>
      <sub><b>⚙️ Advanced Engine</b> — bend resolution, corner welding, plumb posts, twist, offsets</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/img/04-memory.png" alt="Memory tab" width="100%"><br>
      <sub><b>🧠 Memory</b> — restore-on-open, nameable presets, recent components</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/img/05-account.png" alt="Account tab" width="100%"><br>
      <sub><b>👤 Account</b> — license status, in-app updates, diagnostics</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/img/01-license-gate.png" alt="Activation gate" width="100%"><br>
      <sub><b>🔑 Activation</b> — machine code shown for pre-locking, online + offline activation</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/img/06-toolbar-icons.png" alt="Toolbar icons" width="100%"><br>
      <sub><b>🖌️ Toolbar icons</b> — dark &amp; light SketchUp toolbars, 16px / 24px + SVG sources</sub>
    </td>
  </tr>
</table>

---

## 🚀 Quick Start

1. **Install** — `Extensions → Extension Manager → Install Extension` and pick `railforge.rbz`
   (or one click from the [Extension Warehouse](docs/extension-warehouse.md)).
2. **Prepare your railing** — open your railing model in SketchUp and press the
   <kbd>Prepare Railing Component</kbd> toolbar button
   *(groups posts · leaves rails loose · aligns origin)*.
3. **Select a path** — any connected edges, a group of edges, a curved wall, stairs.
4. **Open the dialog** — <kbd>RailForge Pro</kbd> toolbar button → **Detect**.
5. **Set height in any unit** and press <kbd>Generate Railing</kbd>.

> 💡 **Tip:** the height field accepts `900`, `90 cm`, `0.9 m`, `36`, `3.5 in`, `6'`,
> `3'-6"`, even `3'-6 1/2"` and comma decimals `0,9 m` — with an explicit suffix, the
> unit dropdown is overridden automatically.

---

## 🧭 The Generator

<p align="center">
  <img src="docs/img/02-generator.png" alt="Generator tab" width="720">
</p>

- **Path** — live stats after *Detect*: edge count, path count, total length
  (`143'-8 1/4"` above — exact ft-in display), closed-loop detection.
- **Component** — browse or re-pick from recent components (last 8 remembered),
  instant module size chip + estimated module count.
- **Rail** — height in any unit, end behavior, aspect locking.

### ⚙️ Advanced Engine

| Option | Default | Meaning |
|:---|:---:|:---|
| 🎚️ Bend resolution | `6 in` | Slicing spacing along curves — `1″` ultra-fine → `12″` fast → any custom `1–48″` |
| 📐 Corner angle threshold | `30°` | Turns sharper than this become true corners |
| 🔗 Weld & miter corners | ✅ on | Adjacent modules sliced & re-glued along the corner bisector — *smooth welded joints* |
| 🏗️ Posts plumb-vertical | ✅ on | Off ⇒ posts follow slope (stairs/ramps) |
| 🌀 Twist along path | `0°` | Spiral the profile along the run |
| ↔️↕️ Lateral / vertical offset | `0` | Shift modules off the path surface |
| ✂️ End segment | `Trim` | `Trim` cuts the last module; `Distribute` stretches modules evenly |
| 🔒 Lock aspect ratio | ✅ on | Keeps the module proportional while resizing |

---

## 🧠 Memory & 👤 Account

<p align="center">
  <table>
    <tr>
      <td align="center" width="50%"><img src="docs/img/04-memory.png" alt="Memory" width="460"></td>
      <td align="center" width="50%"><img src="docs/img/05-account.png" alt="Account" width="460"></td>
    </tr>
  </table>
</p>

- **Restore-on-open** — full Generator state (component path included) returns when the
  dialog opens; one toggle to turn off for shared workstations.
- **Presets** — snapshot any settings under a name (*“Balcony steel”*, *“Deck curve”*…),
  load or delete from the list.
- **Updates** — Check ⟶ Download ⟶ Install with live progress; optional automatic
  pre-download. Release notes open from the dialog. See
  [`docs/publishing-and-updates.md`](docs/publishing-and-updates.md) for the release contract.

---

## 🔑 Licensing

Activation is cryptographic — keys are HMAC-SHA256-signed payloads
`base64(json{user, email, type[, expires][, hwid]}).signature`:

- **Online** — enter email + key, press *Activate*.
- **Offline** — paste the key; it validates locally against its signature. No network needed.
- **Machine binding** — the 16-hex **Machine Code** (shown on the gate) locks the seat to
  the first activating PC, or can be pre-locked into the key by your seller.
- **Legacy import** — an installed *Railing Suite v1.x* key migrates to the encrypted vault
  on first run, then is blanked from the old registry. Nothing to do, nothing lost.

<div align="center">
  <img src="docs/img/07-license-generator.png" alt="License Generator tool" width="430"><br>
  <sub><b>🧾 Seller tool</b> — rebranded offline key generator
  (<code>tools/license_generator.html</code>) with optional machine-code pre-lock</sub>
</div>

> 🔐 **At rest:** license + memory slots are sealed with AES-256-CBC (fresh random IV per
> write) + HMAC-SHA256 over IV‖ciphertext, keys derived from the PC fingerprint
> (encrypt-then-MAC). A tampered or moved file rebuilds defaults — it never crashes and
> never leaks.

---

## 🔄 Update flow

```mermaid
flowchart LR
    A[⏰ Background / press Check] --> B[🔎 Compare versions]
    B -->|newer| C[⬇️ Stream .rbz asset<br>to temp dir + progress]
    B -->|same| Z[(✅ Up to date)]
    C --> D{👤 Press Install}
    D --> E[📦 Sketchup.install_from_archive]
    E --> F[🎉 Restart if asked]
```

Network work runs on a worker thread; SketchUp API only on the main thread. Nothing
installs without your click.

---

## 🧪 For Developers

<details open>
<summary><b>Project anatomy</b></summary>

```text
railforge/
├── railforge.rb               # entry point + version constants
├── railforge/core/            # PURE Ruby — no SketchUp dependency, fully tested
│   ├── common.rb  polyline.rb  planner.rb  units.rb
│   ├── vault.rb   memstore.rb  license.rb
├── railforge/plugin/          # SketchUp glue
│   ├── app.rb  hardware.rb  updater.rb
├── railforge/ui/              # index.html · style.css · app.js  (no external requests)
├── railforge/assets/          # toolbar icons: railforge_open/prepare {16,24}.png + .svg
├── tests/                     # 80 pure-Ruby tests — runs without SketchUp
├── tools/
│   ├── build_rbz.ps1          # builds dist/railforge.rbz (forward-slash zip entries)
│   ├── make_icons.mjs         # regenerates toolbar PNGs —   node tools/make_icons.mjs
│   └── license_generator.html # seller key generator
└── docs/                      # 📚 architecture · testing · publishing · warehouse
```

</details>

<details open>
<summary><b>Build · Test · Check</b></summary>

```powershell
# direct/GitHub installer with self-updater  →  dist/railforge.rbz
powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1

# Extension Warehouse installer (updater omitted)  →  dist/railforge-warehouse.rbz
powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1 -Warehouse

# run the pure-Ruby engine suite (80 tests)
ruby tests\run_tests.rb

# static checks
Get-ChildItem -Recurse -Filter *.rb | ForEach-Object { ruby -c $_.FullName }
node --check railforge\ui\app.js
```

</details>

<details>
<summary><b>📚 Documentation index</b></summary>

| Doc | Contents |
|:---|:---|
| 🏗️ [`docs/architecture.md`](docs/architecture.md) | two-layer design, engine pipeline, crypto, callback contract, updater FSM |
| 🧪 [`docs/testing.md`](docs/testing.md) | how to run/extend the 72-test suite + manual QA protocol |
| 📦 [`docs/publishing-and-updates.md`](docs/publishing-and-updates.md) | version bumps, tags, release asset contract for auto-update |
| 🏪 [`docs/extension-warehouse.md`](docs/extension-warehouse.md) | Warehouse listing checklist + reviewer QC walkthrough |
| 📜 [`CHANGELOG.md`](CHANGELOG.md) · [`LICENSE.md`](LICENSE.md) | history · legal EULA |

</details>

---

<div align="center">

**RailForge Pro** · v2.0.1
Developed by **Ayush Gupta** · Archinsights Studios
*Smooth curves. Welded corners. Every unit. Encrypted.*

</div>
