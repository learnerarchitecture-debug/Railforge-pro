<div align="center">

# 🧪 Testing

**80 pure-Ruby tests certify the engine** — before it ever touched a SketchUp session.

<img src="docs/img/badge-tests.svg" alt="tests 80/80" width="106">

</div>

---

## ▶️ Run the suite

Any Ruby ≥ 3.0 (development used portable 3.2.2):

```powershell
cd railforge
ruby tests\run_tests.rb
```

Expected tail:

```text
PASS 80 auto-install uses install_from_archive and tolerates old arity
80 passed, 0 failed, 80 total
```

Every file also **runs standalone**:

```powershell
ruby tests\tc_units.rb
ruby tests\tc_planner.rb
...
```

### 🕵️ Static checks

```powershell
Get-ChildItem -Recurse -Filter *.rb | ForEach-Object { ruby -c $_.FullName }
node --check railforge\ui\app.js
```

---

## 🗂️ Coverage map

| Suite | Highlights | ✓ |
|:--|:--|:--:|
| 📏 `tc_units.rb` | Exact metric-to-inch scale (mm/cm/m identical); imperial parsing `3'-6"`, `6'`, fractions `4 5/8`, comma decimals; **suffix overrides dropdown**; ft-in display ≤ 1/16″; roundtrip precision; invalid ⇒ `nil` | 14 |
| 🌊 `tc_polyline.rb` | Bisector smoothing, clamps, arc-length sampling, closed loops, unit-length tangents, non-monotonic distance ordering, degenerate safety | 10 |
| 🗺️ `tc_planner.rb` | Chain walk (orientation-agnostic, loops, T-junctions flow-first), split threshold, trim/distribute, flips, slices + cap, miter corners incl. closed-loop closure, whole-plan coherence | 16 |
| 🔐 `tc_vault.rb` | Roundtrip, unique IVs per call, **tamper rejected twice ways**, foreign seeds, malformed ⇒ `nil` never raises | 6 |
| 🧠 `tc_memstore.rb` | License persistence, last-settings + presets + recents roundtrip, frozen-default save, selective deletes, cap 8, updater config, corrupted blobs ⇒ defaults, seed isolation, ui-pref merge | 10 |
| 🔑 `tc_license.rb` | Format + email matching (case-insensitive), tampered signature, HWID payload & store binding, expiry messages, expiring-today, **HTML-generator signature parity** | 13 |
| 🔄 `tc_updater.rb` | Semver compare, largest-.rbz-asset rule, friendly no-release/no-asset errors, JSON-safe snapshots, slash-safe URLs, redirect downloads, repo sanitization, re-entrant start, malformed-repo fail-fast, install API/arity fallback | 11 |

> 💪 **Why it matters:** these are the exact rules the UI depends on — and because the
> core is dependency-free, all of it runs in seconds without opening SketchUp.

---

## ✍️ Add a test

1. Create `tests/tc_<area>.rb`, top:

```ruby
require_relative 'support/testkit'
```

2. Express expectations:

```ruby
Test.it 'describes the expectation' do
  Test.assert_eq(RailForge::Core::Something.compute(x), expected)
end
```

3. Register the file in `tests/run_tests.rb` and re-run.

---

## 🕹️ Manual QA protocol (SketchUp, before publishing)

- [ ] Install `dist/railforge.rbz` on a **clean** machine → menus + toolbar icons appear
- [ ] License gate blocks until a valid key; key **persists after restart** (vault, not registry)
- [ ] Detect on straight / curved / stair / loop selections — stats match the drawing
- [ ] Generate in each unit mode — measure heights in-file (they must be exact)
- [ ] Toggle 🔗 weld corners, 🏗️ plumb posts, 🌀 twist, offsets — inspect joints close-up
- [ ] Memory: preset save/load, restore-on-open across restart, recents behave (cap 8)
- [ ] Updates: Check with no release → clean message; publish one → found → downloaded → installed
- [ ] Legacy suite license auto-migrates on first run and keeps unlocking

---

<div align="center">

**RailForge Pro** · developed by Ayush Gupta — Archinsights Studios
[channel](../README.md) 👈 back to README

</div>
