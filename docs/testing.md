# Testing

The RailForge Pro engine is a **pure-Ruby core with a complete offline test suite** —
every rule the plugin enforces (units, path planning, smoothing, persistence,
crypto, licensing, updater) is checked without opening SketchUp.

## Running the suite

Any Ruby ≥ 3.0 ( developments used 3.2.2, portable):

```powershell
cd railforge
ruby tests\run_tests.rb
```

Expected output ends with:

```
72 passed, 0 failed, 72 total
```

Every `tests/tc_*.rb` file also **runs standalone**:

```powershell
ruby tests\tc_units.rb
ruby tests\tc_planner.rb
...
```

## Syntax + static checks

```powershell
# every Ruby file must compile
Get-ChildItem -Recurse -Filter *.rb | ForEach-Object { ruby -c $_.FullName }

# the dialog script must parse
node --check ui\app.js
```

## What is covered

| Suite | Highlights |
|---|---|
| `tc_units.rb` | All 7 unit modes; metric exactness (mm/cm/m to the exact inch scale); imperial parsing (`3'-6"`, `6'`, fractions `4 5/8`, comma decimals); suffix-overrides-dropdown; ft-in formatting to nearest 1/16 with reduced fractions; parse/format roundtrip within 1/16"; invalid → `nil`. |
| `tc_polyline.rb` | Length, clamping beyond ends, bisector tangent smoothing, non-smooth mode, arc-length sampling, duplicate collapse, loop support, unit-length tangent field, degenerate safety. |
| `tc_planner.rb` | Chain walking (orientation-agnostic, loops, T-junction split flow-first, zero-length skip), run splitting by corner threshold, trim/distribute steps, flip handling, slice positions + cap, corner miter geometry, module estimation, whole-plan agreement. |
| `tc_vault.rb` | Seal/unseal roundtrip, unique blobs per call (random IV), tampered ciphertext rejected, tampered MAC rejected, wrong seed rejected, malformed → `nil` (never raises). |
| `tc_memstore.rb` | License/persistence, last-settings + presets + recents roundtrip, preset validation, selective delete, recents cap + clear, updater config, corrupted blobs → defaults, foreign seed rejection, ui pref merge. |
| `tc_license.rb` | Key format validation, email matching (case-insensitive), tampered signature, missing fields, HWID lock (payload-bound and store-bound), expiry date messages, expiring-today validity, **signature scheme parity with the offline HTML generator**. |
| `tc_updater.rb` | Semver compare, release-JSON parse (largest .rbz asset wins, friendly error when none, friendly error without a release), snapshot shape JSON-safety + completeness, repo sanitization (URLs, `.git` suffix), fail-fast empty repo. |

## Test support kit

`tests/support/testkit.rb` provides a tiny `Test` harness (assertions, sub-tests,
pass/fail counting) so the same expectations run standalone and via the runner.

## Writing new tests

1. Create `tests/tc_<area>.rb`.
2. Top of file:

```ruby
require_relative 'support/testkit'   # standalone-safe harness + load of core
```

3. Express expectations:

```ruby
Test.it 'what should hold' do
  result = RailForge::Core::Something.method(input)
  Test.assert_eq(result, expected)
end
```

4. Add the file to `tests/run_tests.rb` and run the suite.

## Manual QA protocol (SketchUp, before publishing)

1. Install `dist/railforge.rbz` via Extension Manager; confirm menu + toolbar icons.
2. Open the dialog on an empty model → license gate; enter a key → unlocked, persists
   after restart (vault, not registry).
3. Feed prepared + unprepared components; detect straight/curved/stair/loop selections.
4. Generate each unit mode; verify exact heights with a ruler in-file.
5. Toggle weld corners / plumb posts / twist / offsets; inspect joints in closeups.
6. Memory tab: save/reload preset, restore-on-open on restart, recent components.
7. Updates: Check (no release → clean message), tag a release with a new .rbz →
   found → downloaded → installed (restart prompt honored).
8. Old machine: verify a suite (v1.x) license migrates on first run.
