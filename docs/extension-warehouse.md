<div align="center">

# 🏪 Extension Warehouse Submission

The complete checklist for publishing **RailForge Pro** on SketchUp's
Extension Warehouse — packaging rules, listing copy, and the QC walkthrough
reviewers perform.

</div>

---

## ✅ 1 · Pre-submission sanity

| Check | Command / action | Green when |
|:--|:--|:--|
| 🧪 Engine suite | `ruby tests\run_tests.rb` | `80 passed, 0 failed` |
| 🕵️ Ruby syntax | `ruby -c` over every `.rb` | all clean |
| 🕵️ Dialog script | `node --check railforge\ui\app.js` | clean |
| 📦 Installer | `powershell -File tools\build_rbz.ps1` | installs on a clean SketchUp |
| 🖌️ Icons | look at both SketchUp themes | legible on light + dark |
| 🔢 Version | `railforge.rb` | matches the listing |

## 📦 2 · Package rules

`tools/build_rbz.ps1` produces a Warehouse-compatible zip with **forward-slash entry
names** — PowerShell's `Compress-Archive` writes backslashes and *breaks SketchUp's
extractor*, so always use the script. Build the Warehouse edition:

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1 -Warehouse
# → dist/railforge-warehouse.rbz   (submit this one)
```

Included automatically: exactly two top-level items — `railforge.rb` (registrar) and
`railforge/**` (engine, dialog, icons). Excluded by design: `tests/`, `tools/`, `docs/`, `dist/`.

> **Why a separate Warehouse build?** Extension Warehouse forbids extensions that
> download and install their own updates. The `-Warehouse` build omits
> `updater.rb`, writes `railforge/edition` = `warehouse`, hides the Updates card,
> and relies on Extension Warehouse's built-in update system. The direct/GitHub
> build writes `direct` and keeps the self-updater. Both are built from the same
> source and share version, licensing, engine, and UI.

## 📋 3 · Listing metadata

| Field | Value |
|:--|:--|
| 🏷️ Name | **RailForge Pro** |
| ✍️ Tagline | Generate architectural railings along any path — smooth curves, welded corners, every unit system |
| 🧭 Category | *Extension → Drawing Tools / Object Generation* |
| 💰 Price | Commercial (per licensing policy) |
| 🧪 Trial | Wired to the plugin's own key activation |
| 🧱 Minimum SketchUp | 2019 (HtmlDialog + `install_from_archive`) |
| 🌐 Platforms | Windows (macOS supported — verify 2024+ before listing) |
| 📞 Support | contact email in listing + README |

## 🖼️ 4 · Screenshots & assets to attach

Reuse the shipped media in [`docs/img/`](./img) — 1140-px wide, current build:

| Shot | Use |
|:--|:--|
| `02-generator.png` | hero: Generator tab with live path stats |
| `03-advanced-engine.png` | advanced controls close-up |
| `04-memory.png` · `05-account.png` | memory + account/license (direct build shows Updates; Warehouse build omits it) |
| `01-license-gate.png` | activation UX |
| `06-toolbar-icons.png` | iconography, both themes |
| `07-license-generator.png` | seller tool (consider omitting from public listing) |

- [ ] Thumbnail icon 128 px (export from `tools/make_icons.mjs` at 128 if marketing asks)
- [ ] Both light & dark theme frames for reviewers

## 📜 5 · Mandatory compliance

- [x] English, professional strings; no ad-ware, **no telemetry**
- [x] Network usage disclosed: *activation endpoint only* in the Warehouse build
- [x] Third-party self-updater **omitted** from the Warehouse build (EW policy)
- [x] License storage: local + encrypted; *Deactivate this PC* documented
- [ ] Signed extension or standard Warehouse review flow — choose at submission
- [ ] Paste `LICENSE.md` into the listing's EULA field

## 🕹️ 6 · Reviewer QC walkthrough

1. Install from the listing → menu + toolbar appear; toolbar buttons drag/reset freely.
2. Gate blocks until a valid key; wrong key → **specific** error message.
3. Detect with nothing selected → a hint, not an error.
4. Generate defaults on a 3-wall run; measure a railing height in-file.
5. Feed `3'-6 1/2"` in `ft-in` mode → exactly 42.5″.
6. Toggle 🔗 *Weld corners* off/on on the same corner → visible join difference.
7. Memory: preset save/load; restart → restore-on-open (toggle off → no restore).
8. Updates: the Updates card is absent in the Warehouse build; EW's own updater is used.
9. Deactivate → gate returns; stored data is checked **encrypted** (no plaintext keys).

## 🔄 7 · Post-approval

- Version bumps: re-run §1, rebuild both artifacts, **publish the direct build to
  the release feed** ([guide](publishing-and-updates.md)), upload the Warehouse
  build to EW, and sync the listing.
- Support tickets: the debug log (`Account → Open debug log`) carries activation flow
  and engine timings — ask users for that file when triaging.

---

<div align="center">

**RailForge Pro** · developed by Ayush Gupta — Archinsights Studios
[channel](../README.md) 👈 back to README

</div>
