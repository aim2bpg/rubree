# bump-ruby-wasm

Bump the Ruby patch version used for the WASM build.

## Usage

```
/bump-ruby-wasm <new-version>
```

Example: `/bump-ruby-wasm 4.0.6`

## Steps

1. **Create a branch**

   ```
   git checkout -b chore/bump-ruby-<new-version>
   ```

2. **Update `.ruby-version`**
   Replace the current version with `<new-version>`. Then install it locally and reinstall gems:

   ```
   git -C "$(rbenv root)/plugins/ruby-build" pull   # new versions are unknown until updated
   rbenv install <new-version>                       # ~5 min; run in the background
   bundle install
   ```

3. **Update `.wasi-vfs-version` (only if needed)**
   Check https://github.com/kateinoigakukun/wasi-vfs/releases for a newer release; update if so.

4. **Update `.rust-version` (only if needed)**
   If `.wasi-vfs-version` changed, check whether wasi-vfs's `rust-toolchain.toml` now requires a
   different Rust version, and update `.rust-version` to match.

5. **Run and verify the local WASM build**

   ```
   bin/rails wasmify:build   # must succeed without errors
   bin/rails wasmify:pack    # must succeed without errors
   cd pwa && npm run dev     # open the local URL and confirm the app works in the browser
   ```

   The Ruby source of the WASM build comes from `ruby_wasm` (and `wasmify-rails`), not from
   `.ruby-version`. Check that the page footer shows `<new-version>`. If it shows an older patch
   version, `ruby_wasm` has not caught up: add an override of `build_config_aliases` in a rake file
   under `lib/tasks/` that sets the source URL to
   `https://cache.ruby-lang.org/pub/ruby/<X.Y>/ruby-<new-version>.tar.gz`, and list the file in
   the cache keys of `deploy.yml`.

6. **Commit**

   ```
   git add .ruby-version .wasi-vfs-version .rust-version
   git commit -m "⬆️ Ruby <new-version>"
   ```

   (Only `git add` the dotfiles you actually changed.)

7. **Push and open PR**

   ```
   git push -u origin chore/bump-ruby-<new-version>
   ```

   Then open a PR against `main`.

## Notes

- **CI/Deploy cache keys** in `.github/workflows/deploy.yml` are keyed on a hash of **both**
  `.ruby-version` and `Gemfile.lock` — a Ruby version bump always invalidates the cache, so the
  next Deploy run will do a full WASM rebuild. No manual cache action is needed.
- For **Rails framework** version bumps (a separate concern from the Ruby runtime version), use
  `/bump-rails` instead.
