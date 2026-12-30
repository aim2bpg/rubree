# screenshot-guide

Capture annotated screenshots for every feature in Rubree and regenerate all GIFs.
Outputs feed into `docs/usage-guide.md` and serve as visual reference for `/verify-wasm`.

Run after any UI change that affects the visual flow, or when adding a new feature.

## Usage

```
/screenshot-guide
```

## What to keep — retention criteria

A file in `docs/screenshots/` is kept **only if at least one of the following is true**:

| Criterion                           | Check                                              |
| ----------------------------------- | -------------------------------------------------- |
| Referenced in `docs/usage-guide.md` | `grep -r "screenshots/<file>" docs/usage-guide.md` |
| Referenced in `README.md`           | `grep -r "screenshots/<file>" README.md`           |

Everything else is deleted. Run this to audit at any time:

```bash
find docs/screenshots -type f | while IFS= read -r f; do
  rel="${f#docs/}"
  if grep -qrF "$rel" docs/usage-guide.md README.md 2>/dev/null; then
    echo "KEEP   $f"
  else
    echo "DELETE $f"
  fi
done
```

**Why this rule?** Unreferenced images inflate `.git` history permanently — every regeneration
doubles the storage cost. Only files that are actually displayed to a reader justify their size.

**One GIF for each feature.** No static PNGs: a still that matters is a frame of the GIF.

---

## Outputs

```
docs/screenshots/
├── features/   ← one GIF per feature, for usage-guide.md
├── demo/       ← usage_demo.gif, for the README
└── qa/         ← reserved for WASM E2E test snapshots (currently empty)
```

**Current inventory:** one `gif_<feature>.gif` for each feature section of the usage guide
(boot, match, display, captures, named_captures, options, diagram, match_steps, substitution,
snippet, examples, redos, permalink, language, quickref) and `usage_demo.gif` for the README.

## When to run

- After UI, copy or layout changes visible in any feature
- After a new feature is added: add its capture to the script and its section to the guide

---

## Steps

```bash
bin/rails wasmify:build && bin/rails wasmify:pack
(cd pwa && npm run dev) &
PWA_PID=$!
sleep 5
node script/capture_screenshots.mjs            # all, or name some: redos match
kill $PWA_PID
```

The script needs ImageMagick (`convert`), which `.devcontainer/setup.sh` installs. It holds the
viewport, frame delay and colours, so that the animations look alike: red marks what to click,
blue what to type and amber what to read.

Look at every frame of the changed GIFs before committing, for example:

```bash
convert docs/screenshots/features/gif_redos.gif -coalesce miff:- | montage - -tile 4x -geometry 450x+4+4 /tmp/redos.png
```

Commit: `Regenerate the usage screenshots and GIFs`
