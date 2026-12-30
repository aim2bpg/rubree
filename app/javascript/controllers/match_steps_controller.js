import { Controller } from "@hotwired/stimulus";

// Replays a match one step at a time. RegularExpression::MatchTrace made the steps:
// [attempt, pos, ts, te, kind, node, note], where ts..te is the part of the pattern
// and pos is where in the test string it happens.
//
// Each step moves one frame over the smallest railroad box that holds its part of the
// pattern, marks the same part in the pattern text, and shows in the test string what the
// attempt has taken so far, where the cursor is and how far the attempt got (so that
// backtracking can be seen).
//
// It is made to be watched while it plays, so it moves rather than blinks: the frame glides
// from box to box, the characters are kept and only change class, and nothing flashes or shakes.
//
// The results frame is replaced on every input, so this controller is rebuilt and the
// step goes back to the first one.

// How long a step stays, by what it is. A failure and a going back stay longer: they are what
// is worth seeing.
const BASE_MS = {
  try: 260,
  ok: 340,
  fail: 560,
  back: 420,
  done: 900,
  none: 900,
  stop: 900,
};
// A long trace is sped up so that it plays through in about this long at 1×. Slowing it down is not
// squeezed by this: 0.5× is always twice the natural pace.
const BUDGET_MS = 40000;
const MIN_MS = 70;
// What the speed button cycles through: a factor on the time of a step, and what it says.
const SPEEDS = [
  { factor: 2, label: "0.5×" },
  { factor: 1, label: "1×" },
  { factor: 0.5, label: "2×" },
  { factor: 0.25, label: "4×" },
];
const ICONS = {
  try: "→",
  ok: "✓",
  fail: "✗",
  back: "↩\uFE0E",
  done: "✓",
  none: "✗",
  stop: "…",
};
// The last step is not one of the matcher's: it says how the match ended. It looks like the kind it is closest to.
const FINAL_KINDS = ["done", "none", "stop"];
const LOOKS_LIKE = {
  try: "try",
  ok: "ok",
  fail: "fail",
  back: "back",
  done: "ok",
  none: "fail",
  stop: "back",
};
const VISIBLE = { "\n": "↵", "\t": "⇥", "\r": "␍" };
const SINGLE_CHARACTER_NODES = ["lit", "set", "any"];
const HALO_PADDING = 3;

export default class extends Controller {
  static targets = [
    "diagram",
    "panel",
    "counter",
    "seek",
    "first",
    "previous",
    "play",
    "playIcon",
    "pauseIcon",
    "next",
    "last",
    "speed",
    "pattern",
    "string",
    "status",
  ];

  disconnect() {
    this.stop();
  }

  // The panel is rendered only when there is something to replay.
  panelTargetConnected() {
    this.setup();
  }

  setup() {
    // Stimulus calls the target callback before connect, so this has to be ready here.
    this.index = 0;
    this.timer = null;
    this.speed = 1;
    this.halo = null;
    if (!this.hasPanelTarget) return;

    // The panel carries the trace and the texts as JSON, since it is rendered apart from the diagram.
    this.trace = JSON.parse(this.panelTarget.dataset.trace);
    this.messages = JSON.parse(this.panelTarget.dataset.messages);
    this.steps = [...this.trace.steps, this.finalStep()].filter(Boolean);
    this.doneAt = this.steps.flatMap((step, i) =>
      step[4] === "done" ? [i] : [],
    );
    this.patternChars = Array.from(this.trace.pattern);
    this.chars = Array.from(this.trace.string);
    this.reach = this.reachPerStep();
    this.autoScale = this.paceScale();
    this.boxes = this.hasDiagramTarget
      ? [...this.diagramTarget.querySelectorAll("g[data-ts]")].map((g) => ({
          g,
          ts: Number(g.dataset.ts),
          te: Number(g.dataset.te),
        }))
      : [];
    this.stepBoxes = this.steps.map(([, , ts, te, , node]) =>
      SINGLE_CHARACTER_NODES.includes(node) ? this.boxFor(ts, te) : null,
    );
    this.route = new Set();
    this.seekTarget.max = Math.max(this.steps.length - 1, 0);
    this.findEnds();
    this.buildPattern();
    this.buildString();
    this.buildHalo();
    this.render(true);
  }

  // How the search ended, as one more step when the last match does not say it: nothing found, or
  // stopped early. (A match is a step of its own, which comes from the trace.)
  finalStep() {
    const { steps, matches, truncated } = this.trace;
    if (!truncated && matches.length) return null;
    const [attempt, pos] = steps.at(-1);
    return [attempt, pos, 0, 0, truncated ? "stop" : "none", "end", null];
  }

  // The bars at the left and right of the diagram, where a match starts and where it is done.
  findEnds() {
    const root = this.hasDiagramTarget
      ? this.diagramTarget.querySelector("svg > g")
      : null;
    this.startEnd = root?.firstElementChild ?? null;
    this.finishEnd = root?.lastElementChild ?? null;
  }

  // How far into the string each attempt got, up to each step.
  reachPerStep() {
    let attempt = -1;
    let furthest = -1;
    return this.steps.map(([at, pos, , , kind]) => {
      if (at !== attempt) {
        attempt = at;
        furthest = -1;
      }
      if (kind === "ok" || kind === "try") furthest = Math.max(furthest, pos);
      return furthest;
    });
  }

  // 1 when the trace plays through within the budget at its natural pace, less when it has to be sped up.
  paceScale() {
    const total = this.steps.reduce((sum, step) => sum + BASE_MS[step[4]], 0);
    return Math.min(1, BUDGET_MS / total);
  }

  // ---- the controls ----

  first() {
    this.go(0);
  }
  previous() {
    this.go(this.index - 1);
  }
  next() {
    this.go(this.index + 1);
  }
  last() {
    this.go(this.steps.length - 1);
  }
  seek() {
    this.go(Number(this.seekTarget.value));
  }

  go(index) {
    this.stop();
    this.move(index);
  }

  move(index) {
    this.index = Math.min(Math.max(index, 0), this.steps.length - 1);
    this.render(false);
  }

  toggle() {
    if (this.timer) return this.stop();
    if (this.index >= this.steps.length - 1) this.index = 0;
    this.playIconTarget.classList.add("hidden");
    this.pauseIconTarget.classList.remove("hidden");
    this.setPlayLabel(this.messages.pause);
    this.move(this.index);
    this.schedule();
  }

  // One step after another, each held for as long as its kind deserves.
  schedule() {
    const wait = this.delay(this.steps[this.index]);
    this.element.style.setProperty(
      "--step-ms",
      `${Math.round(Math.min(240, wait * 0.8))}ms`,
    );
    this.timer = setTimeout(() => {
      if (this.index >= this.steps.length - 1) return this.stop();
      this.move(this.index + 1);
      this.schedule();
    }, wait);
  }

  delay(step) {
    const { factor } = SPEEDS[this.speed];
    const squeeze = factor > 1 ? 1 : this.autoScale;
    return Math.max(MIN_MS, BASE_MS[step[4]] * squeeze * factor);
  }

  stop() {
    if (this.timer) {
      clearTimeout(this.timer);
      this.timer = null;
    }
    this.element.style.removeProperty("--step-ms");
    if (!this.hasPlayTarget) return;
    this.playIconTarget.classList.remove("hidden");
    this.pauseIconTarget.classList.add("hidden");
    this.setPlayLabel(this.messages.play);
  }

  // Slower, normal, faster. Changing it while playing takes effect from the next step.
  cycleSpeed() {
    this.speed = (this.speed + 1) % SPEEDS.length;
    this.speedTarget.textContent = SPEEDS[this.speed].label;
  }

  setPlayLabel(text) {
    this.playTarget.setAttribute("aria-label", text);
    this.playTarget.title = text;
  }

  key(event) {
    if (
      event.target === this.seekTarget ||
      event.altKey ||
      event.ctrlKey ||
      event.metaKey
    )
      return;
    const moves = {
      ArrowLeft: () => this.previous(),
      ArrowRight: () => this.next(),
      Home: () => this.first(),
      End: () => this.last(),
    };
    if (!moves[event.key]) return;
    event.preventDefault();
    moves[event.key]();
  }

  // ---- building what a step draws on, once ----

  buildPattern() {
    const part = (name) => {
      const span = document.createElement("span");
      span.dataset.part = name;
      return span;
    };
    this.patternParts = {
      before: part("before"),
      at: part("at"),
      after: part("after"),
    };
    this.patternTarget.replaceChildren(...Object.values(this.patternParts));
  }

  // One element for each character of the test string, and one for the position after the last,
  // so that a step changes their classes instead of building them again.
  buildString() {
    const element = (text) => {
      const e = document.createElement("span");
      e.textContent = text;
      return e;
    };
    this.charElements = this.chars.map((char) =>
      element(VISIBLE[char] || char),
    );
    this.charElements.push(element(" "));
    this.stringTarget.replaceChildren(...this.charElements);
  }

  // A single frame, moved over the boxes. It lives in the box that scrolls, so it scrolls with the diagram.
  buildHalo() {
    if (!this.hasDiagramTarget) return;
    this.halo = document.createElement("div");
    this.halo.className = "step-halo";
    this.halo.setAttribute("aria-hidden", "true");
    this.diagramTarget.append(this.halo);
  }

  // ---- drawing a step ----

  // The smallest box that holds the part of the pattern; the last one wins a tie, which is the innermost.
  boxFor(ts, te) {
    let best = null;
    for (const box of this.boxes) {
      if (
        box.ts <= ts &&
        box.te >= te &&
        (!best || box.te - box.ts <= best.te - best.ts)
      )
        best = box;
    }
    return best;
  }

  render(initial) {
    const [attempt, pos, ts, te, kind, node, note] = this.steps[this.index];
    const last = this.steps.length - 1;

    this.counterTarget.textContent = `${this.index + 1} / ${this.steps.length}${this.trace.truncated ? "+" : ""}`;
    this.seekTarget.value = this.index;
    this.firstTarget.disabled = this.previousTarget.disabled = this.index === 0;
    this.nextTarget.disabled = this.lastTarget.disabled = this.index >= last;

    // A new attempt starts on the whole pattern, which is not a place worth pointing at.
    const pointed = note !== "start" && !FINAL_KINDS.includes(kind);
    this.renderPattern(pointed ? ts : 0, pointed ? te : 0, LOOKS_LIKE[kind]);
    this.renderRoute();
    this.renderDiagram(
      this.pointedAt(ts, te, kind, note),
      LOOKS_LIKE[kind],
      initial,
    );
    this.renderString(
      attempt,
      pos,
      kind,
      node,
      this.reach[this.index],
      this.earlier(),
    );
    this.renderStatus(pos, kind, node, note);
  }

  renderPattern(ts, te, kind) {
    const text = (from, to) => this.patternChars.slice(from, to).join("");
    this.patternParts.before.textContent = text(0, ts);
    this.patternParts.at.textContent = text(ts, te);
    this.patternParts.at.className = `step-at step-${kind}`;
    this.patternParts.after.textContent = text(te);
  }

  // The boxes the current attempt has taken a character with and not given back: the way through the
  // pattern so far. It is worked out from the start of the attempt, so that it is right wherever the
  // step was reached from.
  renderRoute() {
    const route = [];
    let attempt = -1;
    for (let i = 0; i <= this.index; i++) {
      const [at, , , , kind] = this.steps[i];
      if (at !== attempt) {
        attempt = at;
        route.length = 0;
      }
      const box = this.stepBoxes[i];
      if (!box) continue;
      if (kind === "ok") route.push(box);
      else if (kind === "back") route.splice(route.lastIndexOf(box), 1);
    }
    const now = new Set(route);
    for (const box of this.route)
      if (!now.has(box)) box.g.classList.remove("step-passed");
    for (const box of now) box.g.classList.add("step-passed");
    this.route = now;
  }

  // What a step points at in the diagram: the left bar when an attempt starts, the right bar when the
  // match is done, otherwise the smallest box that holds its part of the pattern.
  pointedAt(ts, te, kind, note) {
    if (note === "start") return this.startEnd;
    if (kind === "done") return this.finishEnd;
    if (FINAL_KINDS.includes(kind)) return null;
    return this.boxFor(ts, te)?.g ?? null;
  }

  renderDiagram(target, look, initial) {
    if (!this.halo) return;
    this.halo.className = `step-halo step-${look}`;
    this.halo.classList.toggle("step-halo-hidden", !target);
    if (!target) return;

    const container = this.diagramTarget;
    const rect = target.getBoundingClientRect();
    // The bars at the ends are thin, so the frame around them gets more room.
    const pad =
      target === this.startEnd || target === this.finishEnd ? 7 : HALO_PADDING;
    const frame = container.getBoundingClientRect();
    const left =
      rect.left - frame.left - container.clientLeft + container.scrollLeft;
    const top =
      rect.top - frame.top - container.clientTop + container.scrollTop;
    // Without a transition on the first step, so that the frame does not fly in from the corner.
    this.halo.classList.toggle(
      "step-halo-still",
      initial || !this.halo.dataset.placed,
    );
    this.halo.dataset.placed = "true";
    Object.assign(this.halo.style, {
      left: `${left - pad}px`,
      top: `${top - pad}px`,
      width: `${rect.width + pad * 2}px`,
      height: `${rect.height + pad * 2}px`,
    });
    if (!initial) this.keepInView(left, rect.width);
  }

  // Scrolls the diagram only when the frame would leave the part that shows.
  keepInView(left, width) {
    const container = this.diagramTarget;
    const margin = 24;
    const from = container.scrollLeft;
    const to = from + container.clientWidth;
    if (left - margin >= from && left + width + margin <= to) return;

    const centered = left + width / 2 - container.clientWidth / 2;
    const reduced = window.matchMedia(
      "(prefers-reduced-motion: reduce)",
    ).matches;
    container.scrollTo({
      left: Math.max(0, centered),
      behavior: reduced || this.timer ? "auto" : "smooth",
    });
  }

  // Besides what the attempt has taken, the one character a step is about is marked while it is the
  // current step: taken (green), failed on (red) or given back (yellow).
  renderString(attempt, pos, kind, node, reach, earlier) {
    const single = SINGLE_CHARACTER_NODES.includes(node);
    // A step that took or gave back a character is about the one before the cursor; a failure, the one at it.
    const marked = !single ? -1 : kind === "fail" ? pos : pos - 1;
    this.charElements.forEach((element, i) => {
      const classes = ["step-char"];
      if (i >= attempt && i < pos) {
        classes.push("step-taken");
        // The run is drawn as one range, rounded only where it begins and ends.
        if (i === attempt) classes.push("step-taken-start");
        if (i === pos - 1) classes.push("step-taken-end");
      } else if (earlier.has(i)) {
        // Drawn as ranges too, each rounded only where it begins and ends.
        classes.push("step-found", ...earlier.get(i));
      } else if (i >= pos && i < reach) classes.push("step-reached");
      if (i === pos) classes.push("step-cursor");
      if (i === marked && kind !== "try") classes.push(`step-mark-${kind}`);
      const value = classes.join(" ");
      if (element.className !== value) element.className = value;
    });
    // The position after the last character is only there while the cursor is on it.
    this.charElements.at(-1).hidden = pos < this.chars.length;
  }

  // The characters of the matches already found, which stay marked while the next one is looked for,
  // with the class that rounds the start and the end of each range.
  earlier() {
    const marks = new Map();
    for (const i of this.doneAt) {
      if (i >= this.index) break;
      const [from, to] = this.steps[i];
      for (let c = from; c < to; c++) {
        const ends = [];
        if (c === from) ends.push("step-taken-start");
        if (c === to - 1) ends.push("step-taken-end");
        marks.set(c, ends);
      }
    }
    return marks;
  }

  format(template, values) {
    return template.replace(/%\{(\w+)\}/g, (_, key) => values[key] ?? "");
  }

  noteText(note) {
    if (!note) return "";
    const [key, n] = note.split(":");
    return this.format(this.messages[key] || key, { n });
  }

  // One line: what kind of step it is, as a pill (its mark and its word, always the same width), and
  // one short note. What the step is about is not said again here: the pattern row above marks it
  // and the diagram frames it.
  renderStatus(pos, kind, node, note) {
    const element = (tag, className, text) => {
      const e = document.createElement(tag);
      e.className = className;
      if (text !== undefined) e.textContent = text;
      return e;
    };
    const pill = element("span", `step-pill step-${LOOKS_LIKE[kind]}`);
    const icon = element("span", "step-pill-icon", ICONS[kind]);
    icon.setAttribute("aria-hidden", "true");
    pill.append(icon, element("span", "", this.messages[kind]));

    const row = element("div", "flex flex-wrap items-center gap-x-3 gap-y-1");
    row.append(
      pill,
      element(
        "span",
        "text-xs text-gray-400",
        this.note(pos, kind, node, note),
      ),
    );
    // At the end, the totals sit at the right of the same line, so that the panel does not grow.
    if (this.index === this.steps.length - 1) row.append(this.summary());
    this.statusTarget.replaceChildren(row);
  }

  // What is worth saying beyond the kind: which choice or repeat it is (or else what kind of part,
  // unless that is plain from the character) and where in the string. A going back says why.
  note(pos, kind, node, note) {
    const m = this.messages;
    const t = this.trace;
    if (kind === "done") {
      const [from, to] = this.steps[this.index];
      const where = this.format(m.found, { from, to });
      // The count only matters when there is more than one.
      return t.matches.length > 1
        ? `${this.format(m.nth, { number: this.doneAt.indexOf(this.index) + 1 })} · ${where}`
        : where;
    }
    if (kind === "none") return m.exhausted;
    if (kind === "stop")
      return this.format(m.stopped, { count: t.steps.length });

    const what = note
      ? this.noteText(note)
      : node === "lit"
        ? ""
        : m.nodes[node];
    const where = kind === "back" ? m.went_back : this.format(m.at, { pos });
    return [what, where].filter(Boolean).join(" · ");
  }

  summary() {
    const m = this.messages;
    const line = document.createElement("span");
    line.className = "ml-auto text-xs text-gray-500";
    const attempts = new Set(this.trace.steps.map((s) => s[0])).size;
    const backtracks = this.trace.steps.filter((s) => s[4] === "back").length;
    line.textContent = [
      this.format(m.attempts, { count: attempts }),
      this.format(m.backtracks, { count: backtracks }),
    ].join(" · ");
    return line;
  }
}
