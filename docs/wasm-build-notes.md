# WASM Build Notes

This document records the issues encountered and workarounds applied when building Ruby as WebAssembly for Rubree.

## Table of Contents

- [Ruby 3.4 Issues](#ruby-34-issues)
  - [1. Prism parser crashes in WASM](#1-prism-parser-crashes-in-wasm-closed)
  - [2. RubyGems deprecate.rb block passing failure](#2-rubygems-deprecaterb-block-passing-failure-closed)
  - [3. wasmify-rails source URL override broken](#3-wasmify-rails-source-url-override-broken-fixed-in-050)
  - [4. bigdecimal in exclude_gems causes LoadError](#4-bigdecimal-in-exclude_gems-causes-loaderror)
- [Ruby 4.0 Additional Issues](#ruby-40-additional-issues)
  - [5. Gem::Deprecate not loaded in WASM runtime](#5-gemdeprecate-not-loaded-in-wasm-runtime-fixed-in-050)
  - [6. ruby_wasm platform gem incompatible with Ruby 4.0](#6-ruby_wasm-platform-gem-incompatible-with-ruby-40-closed)
- [Host Environment Issues](#host-environment-issues)
  - [7. WASM build fails on arm64 Linux hosts](#7-wasm-build-fails-on-arm64-linux-hosts)
- [Ruby 4.1 Additional Issues](#ruby-41-additional-issues)
  - [8. ruby_wasm source install fails on Ruby 4.1](#8-ruby_wasm-source-install-fails-on-ruby-41-fixed-in-2111)
- [Patches and Workarounds Summary](#patches-and-workarounds-summary)
- [Upstream References](#upstream-references)

---

## Ruby 3.4 Issues

These issues were first discovered during Ruby 3.4.8 WASM support (PR [#527](https://github.com/aim2bpg/rubree/pull/527)). Issues 1–2 also apply to Ruby 4.0.

### 1. Prism parser crashes in WASM (Closed)

- **Status**: No longer reproducible. The original memory fault was due to a misconfiguration in wasmify-rails (source URL override and missing patches). After correcting the setup, the crash does not occur, and the issue is considered resolved upstream.
- **Upstream**: [ruby/prism#4065](https://github.com/ruby/prism/issues/4065)

### 2. RubyGems deprecate.rb block passing failure (Closed)

- **Status**: No longer reproducible. The error was due to an outdated patch and/or old RubyGems version in wasmify-rails. With the latest upstream fixes and correct configuration, the problem does not occur.
- **Upstream**: [ruby/rubygems#9456](https://github.com/ruby/rubygems/issues/9456)

### 3. wasmify-rails source URL override broken (fixed in 0.5.0)

- **Symptom**: WASM build silently uses wrong Ruby source tarball
- **Root cause**: `ruby_wasm` 2.9.0 renamed `build_source_aliases` to `build_config_aliases`, so wasmify-rails 0.4.1's monkey-patch was silently ignored
- **Fix**: [palkan/wasmify-rails#11](https://github.com/palkan/wasmify-rails/pull/11) (merged April 2026) makes the gem override `build_config_aliases` as well, and wasmify-rails 0.5.0 has it. Until then `lib/tasks/wasmify_patches.rake` overrode it to set the source URL of Ruby 4.0.10.
- **Removed**: `lib/tasks/wasmify_patches.rake` overrode only the Ruby 4.0 source URL, which Ruby 4.1 does not use. A clean WASM build (`tmp/wasmify/` and `pwa/public/app.wasm` deleted first) without the file boots and runs Ruby 4.1.0.

### 4. bigdecimal in exclude_gems causes LoadError

- **Symptom**: `LoadError` for bigdecimal during WASM pack
- **Root cause**: `bigdecimal` moved from `ext/` to a bundled gem in Ruby 3.4
- **Fix**: Removed `bigdecimal` from `config/wasmify.yml` `exclude_gems`
- **Upstream**: [palkan/wasmify-rails#7](https://github.com/palkan/wasmify-rails/issues/7)

---

## Ruby 4.0 Additional Issues

These issues appeared when upgrading from Ruby 3.4 to 4.0 (PRs [#528](https://github.com/aim2bpg/rubree/pull/528)–[#530](https://github.com/aim2bpg/rubree/pull/530)).

### 5. Gem::Deprecate not loaded in WASM runtime (fixed in 0.5.0)

- **Symptom**: `uninitialized constant Gem::Deprecate (NameError)` at boot in WASM
- **Root cause**: Ruby 4.0 pre-defines the `Gem` module at the C level, causing `require "rubygems"` to be skipped (it thinks RubyGems is already loaded). But `Gem::Deprecate` and other classes are not actually defined
- **Fix**: [palkan/wasmify-rails#12](https://github.com/palkan/wasmify-rails/pull/12) (merged April 2026) adds `require "rubygems"` before `require "/bundle/setup"` in the gem's `shim.rb`, and wasmify-rails 0.5.0 has it. Until then `lib/tasks/wasmify_patches.rake` patched `shim.rb` the same way. The rake file is removed now, because `shim.rb` already contains the line.

### 6. ruby_wasm platform gem incompatible with Ruby 4.0 (Closed)

Temporary workarounds were required due to lack of Ruby 4.0 platform gem support, but this was resolved with official support in ruby_wasm 2.9.4.
(See details in [ruby/ruby.wasm#636](https://github.com/ruby/ruby.wasm/issues/636))

---

## Host Environment Issues

### 7. WASM build fails on arm64 Linux hosts

- **Symptom**: `bin/rails wasmify:build` aborts with `unsupported platform for fetching WASI SDK: aarch64-linux`
- **Root cause**: ruby_wasm downloads a prebuilt WASI SDK, which has no `aarch64-linux` build. The Dev Container runs as arm64 Linux on Apple Silicon Macs, so the build can't run there.
- **Workaround**: Build on an x86_64 host (Intel Mac/Linux, or a GitHub Codespace). Note that CI does **not** build WASM on PRs — the Deploy workflow only builds after a merge to `main` — so for PRs touching the WASM build (Ruby/Rails/`:wasm`-group gem bumps), verify on x86_64 before merging or watch the Deploy run closely afterwards.

---

## Ruby 4.1 Additional Issues

### 8. ruby_wasm source install fails on Ruby 4.1 (fixed in 2.11.1)

- **Symptom**: with ruby_wasm 2.11.0, `bundle install` failed while building the native extension:
  `Failed to setup stable API: Stable API is needed but could not find a candidate. Try enabling the stable-api-compiled-fallback feature in rb-sys.`
- **Root cause**: rb-sys 0.9.130 has no Rust stable API implementation for Ruby 4.1, so it needs the compiled fallback. The gemspec builds `ext/ruby_wasm/Cargo.toml` directly, so the fallback that `extconf.rb` enables was never applied.
- **Fix**: [ruby/ruby.wasm#684](https://github.com/ruby/ruby.wasm/pull/684), released in 2.11.1, enables the fallback in `Cargo.toml`. `RB_SYS_STABLE_API_COMPILED_FALLBACK` is no longer set anywhere.
- **Still needed**: there is no platform gem for Ruby 4.1, so Bundler builds the source gem. That takes `pkg-config`, `libclang-dev` (installed by `.devcontainer/setup.sh`) and the Rust toolchain from `.rust-version`. It takes minutes on a bundler cache miss; later runs reuse the cached gems.

---

## Patches and Workarounds Summary

There are no patches to the build left in the repository. What was needed for earlier Ruby versions
is gone, and nothing replaces it for Ruby 4.1:

| Was                                                               | Gone because                                                                                                                                                            |
| ----------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `fix-default-parser-parse-y.patch` (Prism crash)                  | The crash no longer happens (see [1](#1-prism-parser-crashes-in-wasm-closed))                                                                                           |
| `fix-deprecate-class-eval-block.patch` (`deprecate.rb`)           | The error no longer happens (see [2](#2-rubygems-deprecaterb-block-passing-failure-closed))                                                                             |
| `lib/tasks/wasmify_patches.rake` (Ruby 4.0 source URL, `shim.rb`) | wasmify-rails 0.5.0 has both fixes (see [3](#3-wasmify-rails-source-url-override-broken-fixed-in-050) and [5](#5-gemdeprecate-not-loaded-in-wasm-runtime-fixed-in-050)) |

What Ruby 4.1 still needs is in [8](#8-ruby_wasm-source-install-fails-on-ruby-41-fixed-in-2111):
a Rust toolchain, because there is no platform gem.

---

## Upstream References

| Issue / PR                                                                                                 | Repository                                                      | Status                            |
| ---------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------- | --------------------------------- |
| [#4065](https://github.com/ruby/prism/issues/4065) Prism parser WASM crash                                 | [ruby/prism](https://github.com/ruby/prism)                     | Closed                            |
| [#9456](https://github.com/ruby/rubygems/issues/9456) `class_eval` block passing in WASM                   | [ruby/rubygems](https://github.com/ruby/rubygems)               | Closed                            |
| [#11](https://github.com/palkan/wasmify-rails/pull/11) `build_source_aliases` rename                       | [palkan/wasmify-rails](https://github.com/palkan/wasmify-rails) | Merged (April 2026, in 0.5.0)     |
| [#12](https://github.com/palkan/wasmify-rails/pull/12) `shim.rb` missing `require "rubygems"` for Ruby 4.0 | [palkan/wasmify-rails](https://github.com/palkan/wasmify-rails) | Merged (April 2026, in 0.5.0)     |
| [#7](https://github.com/palkan/wasmify-rails/issues/7) bigdecimal compatibility with Ruby 3.4              | [palkan/wasmify-rails](https://github.com/palkan/wasmify-rails) | Closed                            |
| [#636](https://github.com/ruby/ruby.wasm/issues/636) Platform gem Ruby 4.0 precompiled binaries            | [ruby/ruby.wasm](https://github.com/ruby/ruby.wasm)             | Closed                            |
| [#684](https://github.com/ruby/ruby.wasm/pull/684) Stable API fallback for Ruby 4.1 in `Cargo.toml`        | [ruby/ruby.wasm](https://github.com/ruby/ruby.wasm)             | Merged (December 2026, in 2.11.1) |
