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
  end: 900,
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
const SVG_NS = "http://www.w3.org/2000/svg";
const ICONS = {
  try: "→",
  ok: "✓",
  fail: "✗",
  back: "↩\uFE0E",
  done: "✓",
  end: "✓",
  none: "✗",
  stop: "…",
};
// The last step is not one of the matcher's: it says how the match ended. It looks like the kind it is closest to.
const FINAL_KINDS = ["done", "end", "none", "stop"];
const LOOKS_LIKE = {
  try: "try",
  ok: "ok",
  fail: "fail",
  back: "back",
  done: "ok",
  end: "ok",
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
    "summary",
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
    // Until the replay is used, the diagram is left as it is: a frame and a tag over it would only be
    // in the way of those who came for the diagram.
    this.idle = true;
    if (!this.hasPanelTarget) return;

    // The panel carries the trace and the texts as JSON, since it is rendered apart from the diagram.
    this.trace = JSON.parse(this.panelTarget.dataset.trace);
    this.messages = JSON.parse(this.panelTarget.dataset.messages);
    this.chars = Array.from(this.trace.string);
    this.steps = [...this.trace.steps, this.finalStep()];
    this.doneAt = this.steps.flatMap((step, i) =>
      step[4] === "done" ? [i] : [],
    );
    this.patternChars = Array.from(this.trace.pattern);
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

  // How the search ended, as one more step: it is over (with how many matches), nothing was found, or
  // it was stopped early. Without it the replay would stop on the last match, as if cut short.
  finalStep() {
    const { steps, matches, truncated } = this.trace;
    const [attempt, pos] = steps.at(-1);
    if (truncated) return [attempt, pos, 0, 0, "stop", "end", null];
    if (!matches.length) return [attempt, pos, 0, 0, "none", "end", null];
    const length = this.chars.length;
    return [length, length, 0, 0, "end", "end", null];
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
    this.idle = false;
    this.stop();
    this.move(index);
  }

  move(index) {
    this.index = Math.min(Math.max(index, 0), this.steps.length - 1);
    this.render(false);
  }

  toggle() {
    if (this.timer) return this.stop();
    this.idle = false;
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
    // The kind of step, written on the frame itself so that the eye does not have to leave the diagram.
    this.haloTag = document.createElement("span");
    this.haloTag.className = "step-halo-tag";
    this.halo.append(this.haloTag);
    // An arrow from the frame to where the match goes back to, drawn while a step gives up a choice.
    this.arrow = document.createElementNS(SVG_NS, "svg");
    this.arrow.setAttribute("class", "step-arrow");
    this.arrow.setAttribute("aria-hidden", "true");
    this.arrowLine = document.createElementNS(SVG_NS, "path");
    this.arrowHead = document.createElementNS(SVG_NS, "path");
    this.arrow.append(this.arrowLine, this.arrowHead);
    // And a dashed frame on the place it goes back to, which also shows it when the boxes are close.
    this.goal = document.createElement("div");
    this.goal.className = "step-goal";
    this.goal.setAttribute("aria-hidden", "true");
    // The three are kept in a layer the size of the diagram and clipped to it. Left to the box, a frame
    // at an edge would widen what it can scroll, and a scrollbar coming and going moves the page.
    this.layer = document.createElement("div");
    this.layer.className = "step-layer";
    this.layer.append(this.arrow, this.goal, this.halo);
    this.diagramTarget.append(this.layer);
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
    this.renderArrow(kind);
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
  // search is over (a match, none, or stopped), otherwise the smallest box that holds its part of the pattern.
  pointedAt(ts, te, kind, note) {
    if (note === "start") return this.startEnd;
    if (FINAL_KINDS.includes(kind)) return this.finishEnd;
    return this.boxFor(ts, te)?.g ?? null;
  }

  // The layer covers the drawing of the diagram and no more.
  sizeLayer() {
    const svg = this.diagramTarget.querySelector("svg.railroad-diagram");
    if (!svg) return;
    const container = this.diagramTarget;
    const frame = container.getBoundingClientRect();
    const rect = svg.getBoundingClientRect();
    const right =
      rect.right - frame.left - container.clientLeft + container.scrollLeft;
    const bottom =
      rect.bottom - frame.top - container.clientTop + container.scrollTop;
    Object.assign(this.layer.style, {
      width: `${right}px`,
      height: `${bottom}px`,
    });
  }

  renderDiagram(target, look, initial) {
    if (!this.halo) return;
    this.sizeLayer();
    this.halo.className = `step-halo step-${look}`;
    this.halo.classList.toggle("step-halo-hidden", !target || this.idle);
    if (!target || this.idle) return;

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

  // While a step gives up a choice, an arrow runs from its frame to the one the match goes back to,
  // which is where the next step is. There is none when it goes back within the same box.
  renderArrow(kind) {
    if (!this.arrow) return;
    const from = this.pointedAt(
      ...this.steps[this.index].slice(2, 4),
      kind,
      this.steps[this.index][6],
    );
    const next = this.steps[this.index + 1];
    const to = next ? this.pointedAt(next[2], next[3], next[4], next[6]) : null;
    // Nor when the search is over: that step is not a place to go back to, only the end of the replay.
    const show =
      kind === "back" &&
      from &&
      to &&
      from !== to &&
      !FINAL_KINDS.includes(next[4]);
    this.arrow.classList.toggle("step-arrow-hidden", !show);
    this.goal.classList.toggle("step-arrow-hidden", !show);
    if (!show) return;

    const container = this.diagramTarget;
    const frame = container.getBoundingClientRect();
    const place = (target) => {
      const rect = target.getBoundingClientRect();
      return {
        x:
          rect.left -
          frame.left -
          container.clientLeft +
          container.scrollLeft +
          rect.width / 2,
        y:
          rect.top -
          frame.top -
          container.clientTop +
          container.scrollTop +
          rect.height / 2,
        w: rect.width / 2 + HALO_PADDING,
        h: rect.height / 2 + HALO_PADDING,
      };
    };
    const a = place(from);
    const b = place(to);
    // Both ends of the arrow stay in view when they fit, so that it is seen to land.
    const left = Math.min(a.x - a.w, b.x - b.w);
    this.keepInView(left, Math.max(a.x + a.w, b.x + b.w) - left);
    Object.assign(this.goal.style, {
      left: `${b.x - b.w - 3}px`,
      top: `${b.y - b.h - 3}px`,
      width: `${b.w * 2 + 6}px`,
      height: `${b.h * 2 + 6}px`,
    });
    // Where the straight line between the centres leaves one box and enters the other.
    const edge = (box, dx, dy) => {
      const k = Math.min(
        dx ? box.w / Math.abs(dx) : Infinity,
        dy ? box.h / Math.abs(dy) : Infinity,
      );
      return { x: box.x + dx * k, y: box.y + dy * k };
    };
    const dx = b.x - a.x;
    const dy = b.y - a.y;
    const start = edge(a, dx, dy);
    const end = edge(b, -dx, -dy);
    // The curve bows up, away from the line of boxes, by a fifth of its length.
    const length = Math.hypot(end.x - start.x, end.y - start.y);
    const midX = (start.x + end.x) / 2;
    const midY = Math.max(6, (start.y + end.y) / 2 - Math.max(14, length / 5));
    const angle = Math.atan2(end.y - midY, end.x - midX);
    const spread = 0.45;
    const tip = 9;
    const wing = (sign) =>
      `${end.x - tip * Math.cos(angle + sign * spread)},${end.y - tip * Math.sin(angle + sign * spread)}`;

    this.arrow.style.width = this.layer.style.width;
    this.arrow.style.height = this.layer.style.height;
    this.arrowLine.setAttribute(
      "d",
      `M${start.x},${start.y} Q${midX},${midY} ${end.x},${end.y}`,
    );
    this.arrowHead.setAttribute(
      "d",
      `M${end.x},${end.y} L${wing(-1)} L${wing(1)} Z`,
    );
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
        classes.push(
          kind === "end" ? "step-taken" : "step-found",
          ...earlier.get(i),
        );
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

  // The kind of step is written as a tag on the frame in the diagram. The same words, with the note,
  // go to the hidden status line, for a screen reader. Nothing else is said on screen: the pattern
  // row and the string already show where the step is.
  renderStatus(pos, kind, node, note) {
    const m = this.messages;
    let word = m[kind];
    if (kind === "done" && this.trace.matches.length > 1)
      word = this.format(m.nth, {
        number: this.doneAt.indexOf(this.index) + 1,
      });
    if (this.haloTag) this.haloTag.textContent = `${ICONS[kind]} ${word}`;
    this.statusTarget.textContent = `${word}: ${this.note(pos, kind, node, note)}`;
    this.summaryTarget.textContent =
      this.index === this.steps.length - 1 ? this.summary() : "";
  }

  // What is worth saying beyond the kind: which choice or repeat it is (or else what kind of part,
  // unless that is plain from the character) and where in the string. A going back says why.
  note(pos, kind, node, note) {
    const m = this.messages;
    const t = this.trace;
    if (kind === "done") {
      const [from, to] = this.steps[this.index];
      return this.format(m.found, { from, to });
    }
    if (kind === "end")
      return this.format(m.total, { count: t.matches.length });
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
    const attempts = new Set(this.trace.steps.map((s) => s[0])).size;
    const backtracks = this.trace.steps.filter((s) => s[4] === "back").length;
    return [
      this.format(m.attempts, { count: attempts }),
      this.format(m.backtracks, { count: backtracks }),
    ].join(" · ");
  }
}
