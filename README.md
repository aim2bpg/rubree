![CI](https://github.com/aim2bpg/rubree/actions/workflows/ci.yml/badge.svg)
![Deploy](https://github.com/aim2bpg/rubree/actions/workflows/deploy.yml/badge.svg)
![Coverage](https://raw.githubusercontent.com/aim2bpg/octocovs/main/badges/aim2bpg/rubree/coverage.svg)
![Code to Test Ratio](https://raw.githubusercontent.com/aim2bpg/octocovs/main/badges/aim2bpg/rubree/ratio.svg)
![Test Execution Time](https://raw.githubusercontent.com/aim2bpg/octocovs/main/badges/aim2bpg/rubree/time.svg)

# Rubree

A Ruby-based regular expression editor.

Inspired by: https://rubular.com

![Site View](https://raw.githubusercontent.com/aim2bpg/rubree/main/app/assets/images/site_view.png)

## Usage

![Rubree usage demo](docs/screenshots/demo/usage_demo.gif)

| Step | Action                                       | What happens                                       |
| ---- | -------------------------------------------- | -------------------------------------------------- |
| 1    | Click **Get started**                        | Opens the Terms of Service modal                   |
| 2    | Click **Agree and Start**                    | Boots the Ruby WASM runtime (~10 s on first visit) |
| 3    | Enter a regex in **Your regular expression** | The railroad diagram is drawn                      |
| 4    | Enter text in **Your test string**           | Matches are highlighted                            |
| 5    | Enter `\1!` in **Substitution**              | Previews the result of `gsub`                      |
| 6    | Open the **ReDoS** tab                       | Checks the pattern for catastrophic backtracking   |

## Features

Each one is shown with an animation in the [usage guide](docs/usage-guide.md).

| Feature                                                                   | Summary                                                                         |
| ------------------------------------------------------------------------- | ------------------------------------------------------------------------------- |
| [Matching](docs/usage-guide.md#2-matching)                                | Every match, with timing and a 1 second limit                                   |
| [Display and escapes](docs/usage-guide.md#3-display-and-escape-sequences) | Wrap lines, show invisibles, interpret `\n` and `\t`                            |
| [Capture groups](docs/usage-guide.md#4-capture-groups)                    | Numbered and [named](docs/usage-guide.md#5-named-captures) groups of each match |
| [Options](docs/usage-guide.md#6-options)                                  | The `i`, `m` and `x` flags                                                      |
| [Railroad diagram](docs/usage-guide.md#7-railroad-diagram)                | The structure of the pattern, to enlarge or copy                                |
| [Match steps](docs/usage-guide.md#match-steps)                            | A step-by-step replay of the match, under the diagram                           |
| [Substitution](docs/usage-guide.md#8-substitution)                        | Preview of `gsub`                                                               |
| [Ruby code](docs/usage-guide.md#9-ruby-code)                              | A script that reproduces the screen                                             |
| [Examples](docs/usage-guide.md#10-examples)                               | Ready-made patterns by category, or a random one                                |
| [ReDoS check](docs/usage-guide.md#11-redos-check)                         | recheck's analysis next to a measurement on this Ruby                           |
| [Permalink](docs/usage-guide.md#12-permalink)                             | The editor state in a link                                                      |
| [Language](docs/usage-guide.md#13-language)                               | English and Japanese                                                            |
| [Quick reference](docs/usage-guide.md#14-quick-reference)                 | Ruby regexp syntax, click to copy                                               |

---

## Technology stack

### ⚙️ Backend

- [Ruby](https://www.ruby-lang.org/en/) 4.1
  > There is no `ruby_wasm` platform gem for Ruby 4.1 yet, so the WASM build compiles it from source
  > (it needs a Rust toolchain). See [WASM Build Notes](docs/wasm-build-notes.md) for details.
- [Ruby on Rails](https://rubyonrails.org/) 8.1
- [Regexp::Parser](https://github.com/ammar/regexp_parser/) a regular expression parser library for Ruby

### 🎨 Frontend

- [Hotwire](https://hotwired.dev/) for building the frontend without using much JavaScript by sending HTML instead of JSON over the wire
- [TailwindCSS](https://tailwindcss.com/) to not have to write CSS at all
- [RailroadDiagrams](https://github.com/ydah/railroad_diagrams) a tiny Ruby+SVG library for drawing railroad syntax diagrams like JSON.org
- [recheck](https://makenowjust-labs.github.io/recheck/) a ReDoS checker for regular expressions, run in a Web Worker in the browser

### 🛠️ Development

- [Foreman](https://github.com/ddollar/foreman/) for jsbundling-rails, cssbundling-rails
- [Lefthook](https://github.com/evilmartians/lefthook/) Fast and powerful Git hooks manager for any type of projects
- [Dev Containers](https://containers.dev/) reproducible development environment via `.devcontainer/`
- [Claude Code](https://claude.ai/code) AI coding agent for development assistance

### 🧹 Linting and testing

- [Rubocop](https://rubocop.org/) the Ruby Linter/Formatter that Serves and Protects
- [ERB Lint](https://github.com/Shopify/erb_lint/) Lint your ERB or HTML files
- [Biome](https://biomejs.dev/) Format, lint, and more in a fraction of a second
- [RSpec](https://rspec.info/) for Ruby testing
- [Playwright](https://playwright.dev/) for E2E testing
- [Octocov](https://github.com/k1LoW/octocov) octocov is a toolkit for collecting code metrics

### 🚀 Build and Deployment

- [Wasmify Rails](https://github.com/palkan/wasmify-rails/) — Build Rails apps into WebAssembly so the application can run in the browser
- [GitHub Pages](https://docs.github.com/en/pages/) — Host the generated static site (Wasm bundles and assets) as the deployment target

### 🤖 Shift-left security

- [Dependabot](https://github.com/dependabot/) automated dependency updates built into GitHub
- [Gitleaks](https://github.com/gitleaks/gitleaks/) Find secrets with Gitleaks
- [Brakeman](https://github.com/presidentbeef/brakeman/) a static analysis security vulnerability scanner for Ruby on Rails applications

### ▶️ CI/CD Tool

- [GitHub Actions](https://docs.github.com/en/actions/) for testing, linting, and building web application and deploy to GitHub Pages

## Getting started

```
git clone https://github.com/aim2bpg/rubree.git
cd rubree
bin/setup
```

Then open http://localhost:3000 in your browser.

For Dev Container setup, linting, running tests against different browser drivers, and testing
the WASM deployment locally, see [Development Guide](docs/development.md).

For an annotated walkthrough of every feature, see [Usage Guide](docs/usage-guide.md).

Where Rubree behaves differently from Rubular on purpose, see
[Differences from Rubular](docs/rubular-differences.md).

## Browser Compatibility

Rubree currently supports **Chrome** and **Edge** only.

### Why are Safari and Firefox not supported?

Safari and Firefox have compatibility limitations with Ruby WebAssembly (Wasmify Rails):

- **Safari**: Ruby Wasm crashes during execution due to WebAssembly asyncify incompatibility
  - Error: `RangeError: Maximum call stack size exceeded`
  - The Ruby WebAssembly runtime crashes when trying to initialize Rails

- **Firefox**: Service Worker script evaluation fails
  - Error: `TypeError: ServiceWorker script evaluation failed`
  - The Service Worker script cannot be evaluated in Firefox's stricter module evaluation

These are fundamental limitations of how Safari and Firefox handle WebAssembly features required by Wasmify Rails. For more details, see [wasmify-rails Issue #7](https://github.com/palkan/wasmify-rails/issues/7).

When accessing Rubree from Safari or Firefox, you will see a warning banner with detailed console error logs for troubleshooting.

## Roadmap

Rubree already covers the core editing/visualization/sharing experience — pattern matching,
capture groups, railroad diagrams, a step-by-step replay of the match, substitution preview, Ruby
code snippets, permalinks, and ReDoS checks. For the full feature checklist and the supported `Regexp::Parser` syntax scope used
for railroad diagram generation, see [Roadmap](docs/roadmap.md).

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/aim2bpg/rubree

## License

This project is licensed under the MIT License, see the LICENSE file for details

## Articles & Announcements

- **X (Twitter) — Launch announcement (2025-11-24)**
  - https://x.com/aim2bpg/status/1992926501482983803

- **はてなブログ — Ruby × Rails × Wasm で動く正規表現エディタ Rubree をリリースしました (2025-11-24)**
  - https://aim2bpg.hatenablog.com/entry/2025/11/25/083000

- **Qiita — Rubular を現代化した正規表現エディタ「Rubree」をリリースしました (2025-11-24)**
  - https://qiita.com/aim2bpg/items/3190cf503456f231b78b

- **DEV.to — Rubree: A Modern Ruby Regex Editor Running Fully in Your Browser (2025-11-24)**
  - https://dev.to/aim2bpg/rubree-a-modern-ruby-regex-editor-running-fully-in-your-browser-5g2b

- **Ruby Weekly #​777 (2025-11-27)**
  - https://rubyweekly.com/issues/777#:~:text=Rubree

- **正規表現エディタ「Rubree」を紹介 - Railsチュートリアル note マガジン (2025-12-03)**
  - https://note.com/yasslab/n/ncb57c9812545

- **関西Ruby会議09 — Project Naraku 外伝 —— レールロード図で照らすOnigmoのバグ (2026-07-18)**
  - https://speakerdeck.com/aim2bpg/project-naraku-wai-chuan-rerurodotu-dezhao-rasuonigmonobagu
