// Regenerates every GIF of docs/screenshots from a running Rubree.
//
//   (cd pwa && npm run dev)                 # after wasmify:build and wasmify:pack
//   node script/capture_screenshots.mjs     # all GIFs
//   node script/capture_screenshots.mjs redos match   # only these
//
// Needs ImageMagick. RUBREE_URL points it at another server, one that shows the
// boot screen like the PWA does.
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const URL_ = process.env.RUBREE_URL || "http://localhost:5173/";
const DOCS = fileURLToPath(new URL("../docs/screenshots/", import.meta.url));
const WIDTH = 1280;
const HEIGHT = 800;
const DELAY = "250"; // 1/100 s per frame, the same for every GIF
// Red: what to click. Blue: what to type. Amber: what to read.
const COLORS = { action: "#e60000", input: "#1d74e0", result: "#b86e00" };
const DATE = "(?<year>\\d{4})-(?<month>\\d{2})-(?<day>\\d{2})";
const DIAGRAM = '[data-match-steps-target="diagram"]';
const PANEL = "turbo-frame#regexp .grid > div:nth-child(2)";

const only = process.argv.slice(2);
const work = mkdtempSync(join(tmpdir(), "rubree-shots-"));
const browser = await chromium.launch();
let page;

const union = (boxes) => {
  const x = Math.min(...boxes.map((b) => b.x));
  const y = Math.min(...boxes.map((b) => b.y));
  return {
    x,
    y,
    width: Math.max(...boxes.map((b) => b.x + b.width)) - x,
    height: Math.max(...boxes.map((b) => b.y + b.height)) - y,
  };
};

// The box around every element the selectors match.
async function area(...targets) {
  const boxes = [];
  for (const target of targets) {
    const locator = typeof target === "string" ? page.locator(target) : target;
    for (const element of await locator.all()) {
      const box = await element.boundingBox();
      if (box) boxes.push(box);
    }
  }
  if (!boxes.length) throw new Error(`Nothing to mark: ${targets}`);
  return union(boxes);
}

// A labelled block of the result panel.
function block(name) {
  const label = page.locator(`${PANEL} label`, { hasText: name }).first();
  return area(label, label.locator("xpath=following::div[1]"));
}

function annotate(raw, out, marks) {
  const args = [raw];
  for (const [box, kind, label, place] of marks) {
    const color = COLORS[kind];
    const x1 = Math.max(2, box.x - 6);
    const y1 = Math.max(2, box.y - 6);
    const x2 = Math.min(WIDTH - 3, box.x + box.width + 6);
    const y2 = Math.min(HEIGHT - 3, box.y + box.height + 6);
    const text = ` ${label} `;
    const width = text.length * 9.4;
    let x = Math.max(2, Math.min(x1, WIDTH - width - 4));
    let y = y1 > 30 && place !== "below" ? y1 - 8 : y2 + 22;
    if (place === "inside") {
      x = x2 - width - 6;
      y = y1 + 24;
    }
    args.push(
      ...["-stroke", color, "-strokewidth", "3", "-fill", "none"],
      ...["-draw", `roundrectangle ${x1},${y1} ${x2},${y2} 6,6`],
      ...["-stroke", "none", "-font", "FreeSans-Bold", "-pointsize", "18"],
      ...["-fill", "white", "-undercolor", color],
      ...["-annotate", `+${Math.round(x)}+${Math.round(y)}`],
      text.replace(/\\/g, "\\\\").replace(/%/g, "%%"),
      ...["-undercolor", "none"],
    );
  }
  args.push(out);
  execFileSync("convert", args);
}

let frames = [];
async function frame(...marks) {
  const raw = join(work, `${frames.length}.raw.png`);
  const out = join(work, `${frames.length}.png`);
  await page.screenshot({ path: raw });
  annotate(raw, out, marks);
  frames.push(out);
}

async function settle(ms = 900) {
  await page.evaluate(() => document.activeElement?.blur());
  await page.mouse.move(2, 400);
  await page.waitForTimeout(ms);
}

async function fill(pattern, test, { options = "", substitution = "" } = {}) {
  await page.fill("#regular_expression_options", options);
  await page.fill("#regular_expression_substitution", substitution);
  await page.fill("#regular_expression_test_string", test);
  await page.fill("#regular_expression_expression", pattern);
  await page.waitForTimeout(2500);
  await settle();
}

const scrollTo = async (locator, offset = 90) => {
  await locator
    .first()
    .evaluate(
      (element, top) =>
        window.scrollTo(
          0,
          element.getBoundingClientRect().top + window.scrollY - top,
        ),
      offset,
    );
  await page.waitForTimeout(500);
};

// Opens the app past the boot screen, in a fresh browser context.
async function open({ booted = true } = {}) {
  await page?.context().close();
  const context = await browser.newContext({
    locale: "en-US",
    viewport: { width: WIDTH, height: HEIGHT },
    permissions: ["clipboard-read", "clipboard-write"],
  });
  page = await context.newPage();
  page.on("pageerror", (error) => console.log("pageerror", error.message));
  page.on("dialog", (dialog) => dialog.accept());
  await page.goto(URL_);
  await page
    .locator("#launch-button:not([disabled])")
    .waitFor({ timeout: 90000 });
  if (!booted) return;
  await page.click("#launch-button");
  await page.click("#tos-agree");
  await page
    .locator("#regular_expression_expression")
    .waitFor({ timeout: 90000 });
  await page.waitForTimeout(3000);
}

const features = {
  async boot() {
    await open({ booted: false });
    await page.waitForTimeout(2000);
    await frame([await area("#launch-button"), "action", "① Get started"]);
    await page.click("#launch-button");
    await page.locator("#tos-agree").waitFor();
    await page.waitForTimeout(800);
    await frame([await area("#tos-agree"), "action", "② Agree and Start"]);
    await page.click("#tos-agree");
    await page.waitForTimeout(2600);
    await frame();
    await page
      .locator("#regular_expression_expression")
      .waitFor({ timeout: 90000 });
    await page.waitForTimeout(4000);
    await frame(
      [await area("#regular_expression_expression"), "input", "③ Pattern"],
      [await area("#regular_expression_test_string"), "input", "Test string"],
    );
  },

  async match() {
    await fill("(hello|world)", "");
    await frame([
      await area("#regular_expression_expression"),
      "input",
      "① Pattern",
    ]);
    await fill("(hello|world)", "hello world foo bar");
    await frame(
      [await area("#regular_expression_test_string"), "input", "② Test string"],
      [await area(`${PANEL} mark`), "result", "Matches"],
      [await area(page.getByText(/avg of/)), "result", "Time"],
    );
    await frame([await block("Match groups"), "result", "Match groups"]);
  },

  async display() {
    const result = () => block("Match result");
    await fill("\\w+", "one\ttwo\nthree");
    await frame([await result(), "result", "Matches", "inside"]);
    const invisibles = page.getByLabel("Show invisibles");
    await invisibles.check();
    await settle();
    await frame(
      [await area(invisibles.locator("xpath=..")), "action", "Show invisibles"],
      [await result(), "result", "Tabs and newlines", "inside"],
    );
    await fill("\\s", "a\\tb");
    await frame([
      await area("#regular_expression_test_string"),
      "input",
      "A typed \\t is two characters",
      "below",
    ]);
    await page.check("#regular_expression_interpret_escapes");
    await page.waitForTimeout(2500);
    await settle();
    await frame(
      [
        await area(
          page.locator("#regular_expression_interpret_escapes").locator(".."),
        ),
        "action",
        "Interpret \\n, \\t",
      ],
      [await result(), "result", "Now a tab matches", "inside"],
    );
  },

  async captures() {
    await fill(
      "(\\d{4})-(\\d{2})-(\\d{2})",
      "Today is 2026-06-07, tomorrow is 2026-06-08",
    );
    await frame([await area(`${PANEL} mark`), "result", "① Matches"]);
    await frame([await block("Match groups"), "result", "② Numbered groups"]);
  },

  async named_captures() {
    await fill(DATE, "Today is 2026-06-07");
    await frame([
      await area("#regular_expression_expression"),
      "input",
      "(?<name>...)",
    ]);
    await frame(
      [await block("Match groups"), "result", "year / month / day", "inside"],
      [await area(DIAGRAM), "result", "Names in the diagram", "below"],
    );
  },

  async options() {
    await fill("hello", "Hello World HELLO hello");
    await frame([
      await area(`${PANEL} mark`),
      "result",
      "Without options",
      "below",
    ]);
    await fill("hello", "Hello World HELLO hello", { options: "i" });
    await frame(
      [await area("#regular_expression_options"), "input", "Options: i"],
      [await area(`${PANEL} mark`), "result", "Any case matches", "below"],
    );
  },

  async diagram() {
    const zoom = '[data-action="click->diagram-modal#open"]';
    const modal = '[data-diagram-modal-target="modal"] > div';
    await fill(DATE, "2026-06-07");
    await frame(
      [await area(DIAGRAM), "result", "① Railroad diagram", "below"],
      [await area(zoom), "action", "② Enlarge"],
    );
    await page.click(zoom);
    await page.waitForTimeout(1200);
    await frame([await area(modal), "result", "Enlarged diagram"]);
    await page.click('[data-diagram-modal-target="modal"] button');
    await fill("ss", "ß SS", { options: "i" });
    await frame([
      await area(DIAGRAM),
      "result",
      "With i, every spelling that matches",
      "below",
    ]);
  },

  async match_steps() {
    const next = '[data-match-steps-target="next"]';
    const tag = ".step-halo-tag";
    // Steps forward until the tag of the frame says what is wanted.
    const until = async (text) => {
      for (let i = 0; i < 30; i++) {
        if (((await page.locator(tag).textContent()) ?? "").includes(text))
          return;
        await page.click(next);
        await page.waitForTimeout(500);
      }
      throw new Error(`No step says ${text}`);
    };
    await fill("(a|ab)c", "abc");
    await scrollTo(page.locator("#diagram-panel"), 60);
    await frame(
      [
        await area('[data-match-steps-target="panel"]'),
        "result",
        "① Match steps",
        "below",
      ],
      [await area(next), "action", "② Step forward"],
    );
    await until("OK");
    await frame(
      [await area(".step-halo"), "result", "a is taken"],
      [await area('[data-match-steps-target="string"]'), "result", "Taken"],
    );
    // The first Back is within one box; go on to the one that goes back to another.
    await until("Back");
    for (let i = 0; i < 10; i++) {
      if (await page.locator(".step-goal:not(.step-arrow-hidden)").count())
        break;
      await page.click(next);
      await page.waitForTimeout(500);
    }
    await frame([
      await area(".step-halo", ".step-goal"),
      "action",
      "No c after a: back to ab",
    ]);
    await until("Match");
    await frame(
      [await area(".step-halo"), "result", "ab, then c: a match"],
      [await area('[data-match-steps-target="string"]'), "result", "Matched"],
    );
    await until("Done");
    await frame([await area(".step-halo"), "result", "Search is over"]);
  },

  async substitution() {
    await fill(DATE, "2026-06-07 and 2025-12-31");
    await frame([
      await area("#regular_expression_substitution"),
      "input",
      "① Substitution",
    ]);
    await fill(DATE, "2026-06-07 and 2025-12-31", {
      substitution: "\\k<day>/\\k<month>/\\k<year>",
    });
    await scrollTo(page.locator("#regular_expression_substitution"), 20);
    await frame(
      [
        await area("#regular_expression_substitution"),
        "input",
        "\\k<day>/\\k<month>/\\k<year>",
      ],
      [await block("Substitution"), "result", "② Result", "inside"],
    );
  },

  async snippet() {
    await fill(DATE, "2026-06-07");
    const show = page.getByText("Show", { exact: true }).first();
    await frame([await area(show), "action", "① Show"]);
    await show.click();
    await scrollTo(page.locator(`${PANEL} label`, { hasText: "Ruby code" }));
    await settle();
    const copy = page.locator('[data-action="click->copy-code#copy"]').first();
    await frame(
      [await block("Ruby code"), "result", "Ruby code"],
      [await area(copy), "action", "② Copy"],
    );
  },

  async examples() {
    const link = page.locator('[data-no-last-selected="true"]');
    const dice = page.locator('[data-regexp-examples-target="diceButton"]');
    await frame(
      [await area(link), "action", "Try an example"],
      [await area(dice), "action", "Random", "below"],
    );
    await link.click();
    await page.waitForTimeout(2500);
    await settle();
    await frame([
      await area("#regular_expression_expression"),
      "result",
      "Loaded",
    ]);
    const open_ = page.getByText("Regex Examples").first();
    await open_.click();
    await page.waitForTimeout(1200);
    const category = page.locator("[data-header-category]").first();
    await frame([await area(category), "action", "① Category"]);
    await category.click();
    const item = page
      .locator('[data-regexp-examples-target="headerItemsScroll"]')
      .locator('[data-action="click->regexp-examples#selectExample"]')
      .first();
    await item.waitFor();
    await page.waitForTimeout(800);
    await frame([await area(item), "action", "② Example"]);
  },

  async redos() {
    const panel = page.locator("#redos-panel");
    const run = async (pattern, expected) => {
      await fill(pattern, "aaaa");
      await panel.getByText(expected).waitFor({ timeout: 60000 });
      await settle();
    };
    await fill("^a+$", "aaaa");
    await frame([await area("#redos-tab"), "action", "① ReDoS tab"]);
    await page.click("#redos-tab");
    await run("^a+$", "Safe (linear)");
    await frame([await area("#redos-panel"), "result", "Safe", "below"]);
    await run("^(a|a)*$", /\d+ (ms )?.*chars|<1 ms/);
    await frame([
      await area("#redos-panel"),
      "result",
      "Vulnerable in theory, fast on this Ruby",
      "below",
    ]);
    await run("(a)\\1*$", "Over 1 second");
    await frame([
      await area("#redos-panel"),
      "result",
      "This Ruby cannot finish either",
      "below",
    ]);
  },

  async permalink() {
    const share = '[data-action="click->permalink#share"]';
    await fill("(hello|world)", "hello world foo");
    await frame([await area(share), "action", "① Copy permalink"]);
    await page.click(share);
    await page.waitForTimeout(500);
    await frame([await area(share), "result", "② Copied", "below"]);
  },

  async language() {
    const toggle = '[data-test="locale-toggle"]';
    await fill("(hello|world)", "hello world foo");
    await frame([await area(toggle), "action", "① EN / JP"]);
    await page.click(toggle);
    await page.waitForTimeout(4000);
    await settle();
    await frame([
      await area(toggle),
      "result",
      "② Japanese, input kept",
      "below",
    ]);
  },

  async quickref() {
    await fill("(hello|world)", "hello world");
    const heading = page.getByText("Regex Quick Reference", { exact: true });
    await page.evaluate(() => window.scrollTo(0, document.body.scrollHeight));
    await page.waitForTimeout(800);
    await frame([
      await area(heading, heading.locator("xpath=following::div[1]")),
      "result",
      "Click a token to copy it",
    ]);
  },
};

// The GIF at the top of the README.
async function demo() {
  await open({ booted: false });
  await page.waitForTimeout(2000);
  await frame([await area("#launch-button"), "action", "Click to start"]);
  await page.click("#launch-button");
  await page.click("#tos-agree");
  await page
    .locator("#regular_expression_expression")
    .waitFor({ timeout: 90000 });
  await page.waitForTimeout(3000);
  await fill("(hello|world)", "hello world foo");
  await frame([await area(`${PANEL} mark`), "result", "Matches"]);
  await frame([await area(DIAGRAM), "result", "Diagram", "below"]);
  await fill("(hello|world)", "hello world foo", { substitution: "\\1!" });
  await frame([await block("Substitution"), "result", "Substitution"]);
  await page.click("#redos-tab");
  await page.locator("#redos-panel").getByText("Safe").waitFor();
  await settle();
  await frame([await area("#redos-panel"), "result", "ReDoS check", "below"]);
}

function gif(path) {
  execFileSync("convert", [
    ...["-delay", DELAY],
    ...frames,
    ...["-resize", "900x", "-loop", "0", "-layers", "optimize"],
    path,
  ]);
  console.log(`${path} (${frames.length} frames)`);
}

try {
  for (const [name, capture] of Object.entries(features)) {
    if (only.length && !only.includes(name)) continue;
    frames = [];
    if (name !== "boot") await open();
    await capture();
    gif(join(DOCS, "features", `gif_${name}.gif`));
  }
  if (!only.length || only.includes("demo")) {
    frames = [];
    await demo();
    gif(join(DOCS, "demo", "usage_demo.gif"));
  }
} finally {
  await browser.close();
  rmSync(work, { recursive: true, force: true });
}
