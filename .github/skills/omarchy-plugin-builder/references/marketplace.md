# Marketplace-ready (never submit)

The user's policy: make every plugin pass the marketplace's checks, but never file the submit or verify issues. Source: github.com/omacom/omarchy-plugin-marketplace (`SECURITY.md`, `SUBMISSION.md`, `VERIFICATION.md`, `scripts/build-catalog.mjs`, `scripts/security-baseline-*.mjs`, `site/assets/js/compat-check.js`). Approval is a listing decision, not a security review: plugins run unsandboxed.

## Repository

- **One plugin per public GitHub repo**, at the root: `manifest.json`, `README.md`, and `LICENSE` (or `LICENCE`/`COPYING`, any extension). There is exactly one `manifest.json` in the root or one level down, and no symlinks anywhere.
- `ghn` creates repos **private**. Making the repo public is the user's call, and must happen before any submission.
- **Preview:** optional root `preview.png|jpg|jpeg|webp|avif`, at most 50 MiB and 40,000,000 pixels. The marketplace strips metadata and makes its own thumbnails.
- **Tags and releases** aren't required. Installs and updates (`omarchy plugin add|update`) follow the default branch HEAD. Bump `version` in the manifest when behavior changes.
- **Updates to a listed plugin** are pinned to a full 40-character HEAD SHA through the verify form. Until then the listing shows `Update unverified`.

## Manifest (stricter than `omarchy plugin validate`)

- `schemaVersion: 1`.
- `id`: lowercase `^[a-z0-9][a-z0-9._-]*$`, at most 128 characters, permanent and globally unique, never `omarchy.*`. Retired IDs can't be reused.
- Non-empty `name` (≤120), `version` (≤64), `author` (≤120), `description` (≤500). Optional `license` as an SPDX ID (≤120).
- `kinds` from `bar`, `bar-widget`, `menu`, `overlay`, `panel`, `service`, each with its entry point.
- Entry points are safe relative paths to real files.
- Extra keys (`homepage`, `keepLoaded`, `barWidget.description`/`aliases`/`defaults`/`schema`) are tolerated.

The ID convention for this user: `io.github.<org>.<name>` for github.com orgs, `codes.prad.<org>.<name>` for prad.codes orgs. Nothing verifies the namespace against the owner, but keep it truthful.

## README

Content isn't parsed, but the submission checklist attests to these sections. The baseline scan also reads every README line, so wording matters. Use these headings:

1. Title, a one-line description, and an image embed of `preview.png` if there is a preview.
2. **Requirements / Dependencies**: every external program, package, service, and permission. Phrase optional privilege negatively ("No sudo is required"), because a bare `sudo`/`pkexec` anywhere in the README marks the plugin `review-required`.
3. **Install**: `omarchy plugin add https://github.com/<org>/<repo>.git --enable`
4. **Usage**: clicks, keys, `omarchy-shell <id> <method>` IPC, and `omarchy-shell shell summon <id>`.
5. **Configure**: `omarchy bar set <id> <key> <value> --json` (bar widgets) and any config file paths.
6. **Update**: `omarchy plugin update <id>`
7. **Remove**: `omarchy plugin remove <id>`, plus `rm -r` of any state or config the plugin writes.
8. **License**.

Shell code fences (`sh`, `bash`, …) in the README are scanned as scripts unless their heading or adjacent paragraph says development, contributing, or testing. Keep install snippets free of `curl | sh` and unpinned `git clone && make`.

## Security baseline (what blocks or flags)

**Findings** make the result `needs-fixes`:

- `curl`/`wget` output piped or substituted into a shell or interpreter, or downloaded to a file that is then run.
- `cargo install --git` without `--rev <40-hex>`.
- An external `git clone`/`fetch`/`pull` followed by building or running it, without a reliable `git checkout --detach <40-hex>` first (chained with `&&` or under `set -e`).
- `NOPASSWD` granting ALL, a wildcard path, a shell or interpreter, or `kill`/`systemctl`/file tools without arguments.
- A PID read from a predictable `/tmp/*.pid` (or `${XDG_RUNTIME_DIR:-/tmp…}`) passed to `sudo`/`pkexec kill`.

The last two block publication outright. Fixes: remove download-and-execute paths, pin external source to a full commit, and keep runtime state in `$XDG_RUNTIME_DIR` (owner-only).

**Capabilities** make it `review-required`. They are allowed, but must be documented:

- an install/setup/uninstall-named file
- a package-manager command (`pacman -S`, `yay`, `pip install`, `npm install`, `cargo install`, `omarchy pkg add`, …)
- non-negated `sudo`/`pkexec`
- `systemctl`/`systemd-run` or `*.service` files
- sudoers edits
- an executable binary (ELF/PE/Mach-O, mode 755)
- remote builds from the plugin's own repo

**Scope:** shell files, extensionless or executable files, `bin/` and `scripts/`, entry points, launcher literals in `.qml`/`.js`/`.py`/`.desktop`/`.service` (including Quickshell `command: [...]` arrays and `sh -c` payloads), and the root README. Excluded: `.github`, `docs`, `test(s)`, `spec(s)`, `fixtures`, `coverage`, `node_modules`.

**Limits:** 1,000 relevant files, 8 MiB of text, 512 KiB per text file. A non-executable binary in a scanned path fails closed.

verify.md (steps 2, 4, 5) reproduces these checks locally.

## Compat checker (publish.html#check)

- **Errors:**
  - an unqualified palette `Color.*`
  - removed `Color.bg`/`fg`-family keys
  - `serviceFor`/`firstPartyServiceFor("omarchy.*")` (lock, polkit and fingerprint always; others unless the kind is `bar`)
  - raw `pluginRegistry.firstPartyPlugins`/`services`/`loadPlugin`/`unloadPlugin`
  - spawning `quickshell`/`qs`
- **Warnings:**
  - a bar-widget entry that never mentions `vertical`/`barSize`/`fixedEdge`
  - `defaultSection: "center"` (it lands in centerEnd)
