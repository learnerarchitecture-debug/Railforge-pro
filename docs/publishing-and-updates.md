# Publishing & automatic updates

RailForge Pro's auto-updater consumes a **public release feed**. Every installed copy
checks the feed for a newer `VERSION`, downloads the attached .rbz and installs it
through SketchUp's Extension Manager. This guide covers the exact steps a release
requires, so downloads always land.

## The feed contract

The plugin GETs:

```
https://api.github.com/repos/<owner>/<repo>/releases/latest
```

The repository is configured product-side (the default repo is compiled into
`plugin/updater.rb` as `DEFAULT_REPO`); users never type it anywhere.

**A release is understood by the plugin when:**

| Aspect | Requirement |
|---|---|
| `tag_name` | `v2.0.1`-style semver (a leading `v` is optional), compared against `RailForge::VERSION` |
| Assets | **exactly one (or the largest) `.rbz` file attached** — e.g. `railforge-2.0.1.rbz` |
| Asset name | must end in `.rbz` |
| Draft/pre-release | must be **published** (latest endpoint only sees final releases) |

The release's `html_url` is offered to users as *View release notes*.

## Version bump checklist (before tagging)

1. `railforge.rb` — bump `VERSION = '2.0.1'` (this is the semver the updater compares).
2. `CHANGELOG.md` — add the `[2.0.1]` section.
3. `ui/index.html` — footer/chip version references are pushed at runtime from
   `RailForge::VERSION`, so no edits needed there.
4. Run the suite + syntax checks (see [testing.md](testing.md)).
5. Build the installer:

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1
# → dist\railforge.rbz   (rename to railforge-2.0.1.rbz optional)
```

6. Install the built rbz on a clean machine and smoke-test generation once.

## Performing a release

```powershell
# 1. commit
git add -A
git commit -m "RailForge Pro 2.0.1"

# 2. tag the version exactly as VERSION
git tag v2.0.1
git push origin main --tags

# 3. create the GitHub release for the tag and UPLOAD dist\railforge.rbz as an asset
# (via the web UI: Releases → Draft new release → choose tag v2.0.1 →
#  drag dist\railforge.rbz into the attachments → Publish)
```

The **publish** action is what makes the copy visible to `releases/latest` — draft
releases and tags without a published release are invisible to the updater.

### What users experience

1. The dialog (Account tab, or automatically in the background when *download
   automatically* is on) reports **Update found**.
2. **Download** streams the attached rbz into SketchUp's temp dir with a live progress bar.
3. **Install** hands the file to `Sketchup.install_from_file` (main thread) — SketchUp
   shows its native Extension Manager install prompt; a restart is requested if needed.

Failure cases degrade gracefully: no network → error text in the Account card; no asset
attached → a precise "no installer attached to the latest release" message. Nothing
installs without the user pressing Install.

## Source repository vs. release repository

- Development happens in the working repository; `git push` there.
- The updater reads the **published releases** of the repo named in `DEFAULT_REPO`
  (`plugin/updater.rb`). If the release feed ever moves to a different repo, change
  that one constant and bump the version — users' stores migrate transparently since
  the repo is validated/sanitized on each check.

## Extension Warehouse releases

When publishing on the Extension Warehouse, the store delivers its own install
experience; the auto-updater doesn't replace Warehouse compliance — keep Warehouse
version tags in sync so both channels agree (see
[extension-warehouse.md](extension-warehouse.md)).
