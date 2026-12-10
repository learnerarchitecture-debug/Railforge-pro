<div align="center">

# 🚢 Publishing & Automatic Updates

**How a release reaches users** — and what the exact contract is so the in-app
updater never misses one.

</div>

---

## 📡 The feed contract

Every installed copy GETs:

```
https://api.github.com/repos/<owner>/<repo>/releases/latest
```

The repository is baked into the product (`plugin/updater.rb → DEFAULT_REPO`,
currently `learnerarchitecture-debug/Railforge-pro`). Users never type it.

**The plugin understands a release when:**

| 🧾 Aspect | ✅ Requirement |
|:--|:--|
| `tag_name` | `v2.0.1`-style semver (a leading `v` is optional); compared against `RailForge::VERSION` |
| 📦 Assets | at least one `.rbz` attached — the **largest** wins |
| 📝 Asset name | must end in `.rbz`, e.g. `railforge-2.0.1.rbz` |
| 👁️ Visibility | release must be **published** — drafts & pre-releases are invisible to `latest` |

The release's webpage doubles as the **“View release notes”** button target in the UI.

---

## 🧾 Version bump checklist

- [ ] 1️⃣ `railforge.rb` → `VERSION = '2.0.1'` (the semver the updater compares)
- [ ] 2️⃣ `CHANGELOG.md` → add the `[2.0.1]` section
- [ ] 3️⃣ UI chips auto-follow — dialog versions are pushed from `RailForge::VERSION` at runtime
- [ ] 4️⃣ `ruby tests\run_tests.rb` → **80/80**, plus syntax checks (see [testing.md](testing.md))
- [ ] 5️⃣ Build both artifacts:

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1
# → dist/railforge.rbz            (direct/GitHub, self-updater included)

powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1 -Warehouse
# → dist/railforge-warehouse.rbz  (EW submission, updater omitted)
```

- [ ] 6️⃣ Smoke-test both rbz files on a clean machine (generation once, license persists)

---

## 🚀 Ship it

```powershell
# 1) commit + tag (tag = VERSION exactly)
git add -A
git commit -m "RailForge Pro 2.0.1"
git tag v2.0.1
git push origin main --tags

# 2) GitHub → Releases → Draft a new release → pick tag v2.0.1
#    → drag dist/railforge.rbz into attachments → ✅ Publish
```

> ⚠️ **Publishing is the magic step.** A tag without a *published* release — or a release
> without an attached `.rbz` — is invisible to the updater. If users report staying on an
> old version, check those two things first.

---

## 👥 What users experience

```mermaid
sequenceDiagram
    participant UI as 🖥️ Account tab
    participant App as ⚙️ Updater (worker)
    participant GH as 🌐 Release feed
    participant SK as 📦 SketchUp installer
    UI->>App: Check (or silent auto-check)
    App->>GH: releases/latest
    GH-->>App: v2.1.0 + .rbz asset
    App-->>UI: 🔔 Update found: v2.1.0
    UI->>App: Download
    App-->>UI: ⏳ progress… → 📦 ready
    UI->>App: Install (main thread)
    App->>SK: install_from_archive(.rbz)
    SK-->>UI: 🎉 restart if needed
```

| 🩹 Failure | User-visible behavior |
|:--|:--|
| No network | clear error text in the Account card, nothing breaks |
| No `.rbz` on the release | precise “no installer attached to the latest release” message |
| Same version | friendly “You are up to date (v2.0.1)” |

Nothing installs without the user pressing **Install** — even with auto-download on.

---

## 🕳️ Source repo vs. feed repo

- Development pushes happen in your working repository (`main` branch).
- The updater follows the repo named in `DEFAULT_REPO`. If the feed ever moves, update
  that one constant, bump the version, ship it — the repo value is re-validated on every
  check, so already-installed copies follow the *new* version's constant.

## 🏪 Warehouse pairing

When the Extension Warehouse is also a channel, keep its listing version in lockstep with
the feed so both paths offer the same build
(see [`extension-warehouse.md`](extension-warehouse.md)).

---

<div align="center">

**RailForge Pro** · developed by Ayush Gupta — Archinsights Studios
[channel](../README.md) 👈 back to README

</div>
