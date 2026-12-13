---

name: ci-cd-pipeline
description: How Rubree's local setup (.devcontainer/setup.sh), CI (ci.yml), and Deploy (deploy.yml) connect — dotfile-driven tool versions, WASM build caching, Dependabot grouping/auto-merge, Lefthook hook scope, and the Chrome/Edge-only browser support constraint. Use when changing CI/CD workflows, the devcontainer, dependency automation, or anything that touches the WASM build or deploy pipeline.
---

# CI/CD Pipeline

The "how this project runs" knowledge already lives in a few well-maintained files. Rather than
duplicating it (and risking drift), here is a map of where to look and how the pieces connect.

## 1. Local environment setup — `.devcontainer/setup.sh`

Installs Ruby (rbenv), Node.js (nvm), Rust + wasi-vfs, Playwright browsers, Chrome, and
Gitleaks. Every tool version comes from a dotfile (`.ruby-version`, `.node-version`,
`.rust-version`, `.wasi-vfs-version`) — bump the dotfile and setup.sh picks it up automatically.
Claude Code itself is opt-in via a `.install-claude-code` marker file (gitignored).

## 2. CI — `.github/workflows/ci.yml`

Runs on every PR to `main`, and on push to `main` except for doc-only changes
(`paths-ignore: ['**/*.md']`). Jobs:

- **Lint**: Rubocop, ERB Lint (Ruby), Biome (frontend)
- **Security**: Gitleaks (secret scan), Brakeman (SAST)
- **Test**: full RSpec suite with coverage reporting via octocov (see the `testing-guidelines`
  skill for the thresholds it enforces)

All jobs read the same `.ruby-version` / `.node-version` dotfiles as `setup.sh`, so local and CI
environments stay in sync.

## 3. Deploy — `.github/workflows/deploy.yml`

Triggered after CI succeeds on `main`. Builds `ruby.wasm` (`wasmify:build` / `wasmify:pack`),
builds the PWA frontend, and publishes the static site to GitHub Pages.

The WASM build uses **two-tier cache keys** scoped to the `:wasm` bundle group, computed by
`script/wasm_build_fingerprint.rb` (run with `BUNDLE_ONLY=wasm`, same Bundler definition as
`wasmify:build`) — see the inline comment in `deploy.yml` for the full rationale:

- **`exts` fingerprint** (rubies/build artefact cache): native-extension gems only. The cached
  `rubies/*.tar.gz` filename embeds an MD5 of exactly these gem versions, so this key rotates
  if and only if a cross-compile is needed.
- **`all` fingerprint** (compiled ruby.wasm module cache): every `:wasm`-group gem, because the
  whole bundle is embedded into ruby.wasm (`require "/bundle/setup"`). A pure-Ruby gem bump
  rotates only this key — the module is rebuilt but the compiled tarball is reused.
- Both keys also hash `.ruby-version`, `config/wasmify.yml`, `ruby_wasm_patches/**`, and
  `lib/tasks/wasmify_patches.rake`, since those change build output too.

Hashing the whole `Gemfile.lock` instead would invalidate both caches on every Dependabot bump —
including dev/test gems that never reach the WASM build — costing 12+ min per deploy. Hashing
too little is worse: a stale `exts` key causes a tarball-name mismatch, forcing a slow rebuild
**and** a permanent "cache hit, not saving" loop (the PR #635/#636 bug).

**Takeaway**: when bumping a tool version (Ruby, Node, Rust, wasi-vfs), update the relevant
dotfile — setup.sh, ci.yml, and deploy.yml all key off it, so one edit propagates everywhere.
`/bump-ruby-wasm` and `/bump-rails` already encode the right file list for those upgrades.

## Common patterns — what to do and what to avoid

```yaml
# ✅ bump a tool version by editing the dotfile — setup.sh, ci.yml, and deploy.yml all read it
$ echo "4.0.6" > .ruby-version   # one edit propagates everywhere

# ❌ hardcode the version inside ci.yml — setup.sh and deploy.yml won't see the change,
#    and local/CI environments fall out of sync
- uses: ruby/setup-ruby@v1
  with:
    ruby-version: "4.0.6"   # now diverged from .ruby-version
```

```yaml
# ✅ WASM cache keys use the wasm-group fingerprints + build-input files (deploy.yml)
key: ...-${{ hashFiles('.ruby-version', 'config/wasmify.yml', 'ruby_wasm_patches/**', 'lib/tasks/wasmify_patches.rake') }}-${{ steps.wasm-fingerprint.outputs.exts }}-ruby-wasm

# ❌ hash the whole Gemfile.lock — every Dependabot bump (rubocop, rspec, sqlite3…)
#    busts both caches and triggers a 12+ min cross-compile that changes nothing
key: ...-${{ hashFiles('.ruby-version', '**/Gemfile.lock') }}-ruby-wasm

# ❌ hash only .ruby-version — a native-extension gem bump won't bust the cache;
#    the rubies/*.tar.gz filename mismatch then forces a slow rebuild on every
#    deploy AND a permanent "cache hit, not saving" loop (PR #635/#636)
key: ...-${{ hashFiles('.ruby-version') }}-ruby-wasm
```

```yaml
# ✅ docs-only push to main — ci.yml path filter skips the run and the deploy
#    (PRs always run CI, because the jobs are required status checks)

# ❌ add paths-ignore to the pull_request trigger — a docs-only PR then never
#    gets its required checks and cannot be merged (PR #938)
```

## Automation notes

- **Dependency updates**: Dependabot runs daily (`.github/dependabot.yml`) and groups related
  packages (e.g. `rails`, `rubocop`, `tailwindcss`) into single PRs to cut down on noise.
  Non-major-version bumps auto-merge with squash via `.github/workflows/auto-merge.yml`.
  A `cooldown` delays new releases (major 30 days, minor 14, patch 7), so a fresh release with
  no Dependabot PR yet is expected, not a misconfiguration — bump it by hand if it can't wait.
  Ruby/Node versions live in dotfiles that Dependabot doesn't track; bump those manually.
- **CI path filters**: `ci.yml` skips `push` runs when only `**/*.md` files change. The
  `pull_request` trigger has no filter on purpose, since the `main` ruleset requires its jobs.
- **Git hooks (Lefthook)**: `pre-commit` runs the linters (Rubocop, ERB Lint, Biome), Gitleaks,
  Brakeman, and the RSpec suite (default Playwright/Chromium driver) — there is no `pre-push`
  hook. Cross-browser system specs (Firefox, WebKit, Selenium/Chrome) run only in CI, as the
  matrixed `system_test` job in `ci.yml` — moved there (2026-11) because running all three
  locally on every push was slow and, on arm64 hosts (Apple Silicon), the Selenium/Chrome leg
  couldn't run at all (see the Browser support note below). A failing hook usually means CI
  would fail too — fix the underlying issue rather than skipping hooks. If every Ruby hook fails
  with `Bundler::GemNotFound` right after pulling merged Dependabot PRs, run `bundle install` —
  the local gems are just behind the lockfile.
- **Biome CLI version vs. `biome.json`'s `$schema` can drift apart**: `package.json` pins
  `@biomejs/biome`, but `biome.json`'s `$schema` URL is a separate, unpinned reference — if the
  installed CLI moves ahead of it (e.g. after a Dependabot bump merges without anyone touching
  `biome.json`), `bin/yarn biome check` can start failing on files nobody just edited, because
  the newer CLI applies formatting rules the schema comment doesn't reflect. This blocks the
  `pre-commit` hook for _any_ commit, not just ones that touch those files. To tell whether a
  `biome check` failure is pre-existing (schema drift) vs. caused by your change, `git stash` your
  changes and re-run it against the unmodified branch — if it still fails, it's drift, not your
  diff. Fix with `yarn biome migrate --write` (updates the schema reference) followed by
  `yarn biome check --write ./` (reformats to match), as a separate commit from any unrelated
  work — diff the result to confirm the changes are whitespace/formatting only.
- **Browser support**: Rubree only supports Chrome and Edge. Ruby Wasm is incompatible with
  Safari's WebAssembly asyncify and with Firefox's stricter Service Worker module evaluation (see
  README → Browser Compatibility for the exact errors). Don't expect WASM-related changes to
  work in Safari or Firefox.
- **Content Security Policy is intentionally disabled**: `config/initializers/content_security_policy.rb`
  is fully commented out. A standard CSP would break the app: WebAssembly execution requires
  `wasm-unsafe-eval`, and Importmap requires inline scripts. Configuring a working CSP for this
  WASM + PWA setup is a known open problem — do not uncomment and apply the Rails default without
  first resolving those constraints.
- **`sitemap.xml` lastmod is git-driven**: `script/prepare_static_files.sh` (run during Deploy)
  checks whether the current HEAD commit touches any of `pwa/`, `app/`, `public/`, or
  `config/locales/`. If it does not (e.g. a Dependabot-only bump), the existing
  `public/sitemap.xml` is reused unchanged so `lastmod` is not bumped by unrelated commits. If
  content changed, `lastmod` is set to the date of the most recent git commit that touched those
  paths — not today's date. This means the sitemap accurately reflects when the site content last
  changed, not when the last deploy ran.
