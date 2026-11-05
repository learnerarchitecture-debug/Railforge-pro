# Extension Warehouse submission guide

A checklist for publishing **RailForge Pro** on SketchUp's Extension Warehouse.

## 1. Pre-submission sanity

- [ ] `ruby tests\run_tests.rb` → 72 passed, 0 failed.
- [ ] All `.rb` files pass `ruby -c`; `node --check ui\app.js` clean.
- [ ] Built `dist\railforge.rbz` installs on a clean SketchUp (no dev folders).
- [ ] Icons visible in both light and dark SketchUp themes.
- [ ] Version in `railforge.rb` matches the release.

## 2. Package

`tools/build_rbz.ps1` produces a Warehouse-compatible zip with **forward-slash entry
names** (backward-slash entries break the extractor — do NOT use `Compress-Archive`):

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1
```

Included automatically: `railforge.rb`, `railforge/**` (engine), `ui/**`,
`assets/**`. Excluded by design: `tests/`, `tools/`, `docs/`, `dist/`.

## 3. Listing metadata

| Field | Value |
|---|---|
| Name | RailForge Pro |
| Tagline | Generate architectural railings along any path — smooth curves, welded corners, every unit system |
| Category | Drawing → Styles or Objects; suggest *Extension → Drawing Tools / Object Generation* |
| Price | Commercial (per licensing policy) |
| Trial | Warehouse trial is wired to the plugin's own key activation |
| Required SketchUp | 2019 (min ` Sketchup.install_from_file` + HtmlDialog features used) |
| Platform support | Windows (macOS supported; verify on 2024+ before listing) |
| Homepage | see README |
| Support | contact email in the listing + README |

## 4. Mandatory compliance items

- [x] All strings user-visible are English, professional.
- [x] No ad-ware / telemetry; network usage limited to activation + update check
      (disclose in listing: "Connects to the update feed and activation endpoint").
- [x] License storage is local and encrypted; disclose that Deactivation removes it.
- [ ] Signed extension or standard Warehouse review flow (choose when submitting).
- [ ] Screenshots: license gate, Generator tab with detected path, generated railing
      close-up of a welded corner (join quality), Memory + Account tabs, dark and
      light SketchUp theme frames.
- [ ] Thumbnail icon 128px (export from `tools/make_icons.mjs` at 128 if marketing
      asks; the code keeps 16/24 toolbar sizes in `assets/`).
- [ ] End-User License: attach `LICENSE.md` content in the listing's EULA field.

## 5. Warehouse QC walkthrough (what reviewers try)

1. Install from the listing → menu + toolbar appear; toolbar buttons drag if reset.
2. Open dialog: gate blocks until valid key pasted; wrong key shows a specific error.
3. Detect on selected edges; nothing selected → a hint, not an error.
4. Generate with defaults on a simple 3-wall run; measure a railing height in-file.
5. Generate `ft - in` mode with `3'-6 1/2"` and verify 42.5" exactly.
6. Toggle *Weld corners* off/on for a visual difference on the same corner.
7. Memory: preset save/load; recents; restart → last settings restore (toggle off → no restore).
8. Updates: Check → "up to date" (or update found → download → Install → restart).
9. Deactivate → gate returns; file data checked encrypted (no plaintext key strings).

## 6. Post-approval

- Version bumps: re-run §1, rebuild, upload a **new release** to the feed
  (see [publishing-and-updates.md](publishing-and-updates.md)) *and* sync the
  Warehouse listing.
- Support tickets: keep the debug log path handy (`Account → Open debug log`) for
  diagnosis; the log strips no noise — it contains activation flow and engine timings.

---

RailForge Pro · Archinsights Studios
