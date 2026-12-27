import { Controller } from "@hotwired/stimulus";

// ReDoS check: recheck judges the pattern in a Web Worker, then Rubree runs the
// reported attack string on its own Ruby, which knows optimizations recheck
// does not model.
//
// While the ReDoS tab is open, the pattern is checked once typing pauses.
// The panel is inside the results frame, which is replaced on every input, so
// the chosen tab and the last check are kept here and painted back.
// Long enough that a slow attack string, which blocks the app for a second,
// is not run between two keystrokes.
const PAUSE_MS = 800;

export default class extends Controller {
  static targets = [
    "tab",
    "panel",
    "diagramBox",
    "content",
    "box",
    "empty",
    "checked",
    "progress",
    "progressText",
    "failure",
    "failureText",
    "result",
    "unreadable",
    "verdictSection",
    "status",
    "statusIcon",
    "detail",
    "attackSection",
    "attack",
    "hotspotSection",
    "hotspot",
    "ruby",
    "rubyText",
    "rubyIcon",
    "rubyNote",
  ];

  static values = {
    verifyUrl: String,
    messages: Object,
  };

  connect() {
    this.selected ||= "diagram";
    this.paint();
  }

  disconnect() {
    this.unschedule();
    this.stopWorker();
  }

  // Also covers values set without typing, such as an applied example.
  panelTargetConnected() {
    this.schedule();
    this.paint();
  }

  select({ params: { name } }) {
    this.selected = name;
    // Opening the tab does not wait for a pause.
    if (name === "redos" && this.needsCheck()) this.check();
    else this.paint();
  }

  // Runs on every input anywhere on the page.
  schedule() {
    if (this.selected !== "redos" || !this.needsCheck()) return;

    const { key } = this.input();
    if (this.pendingKey === key) return;

    this.unschedule();
    this.pendingKey = key;
    this.timer = setTimeout(() => this.check(), PAUSE_MS);
    this.paint();
  }

  unschedule() {
    clearTimeout(this.timer);
    this.pendingKey = null;
  }

  needsCheck() {
    const { pattern, key } = this.input();
    if (!pattern) return false;
    return this.state?.key !== key || this.state.phase === "failure";
  }

  // Left and right arrow keys move between the tabs.
  move(event) {
    const step = { ArrowLeft: -1, ArrowRight: 1 }[event.key];
    if (!step) return;

    event.preventDefault();
    const tabs = this.tabTargets;
    const index = tabs.indexOf(event.currentTarget);
    const next = tabs[(index + step + tabs.length) % tabs.length];
    next.focus();
    next.click();
  }

  // The Playground takes no input from outside, so have the pattern ready.
  copy() {
    navigator.clipboard
      ?.writeText(this.shownLiteral)
      .catch((error) => console.warn("Failed to copy pattern:", error));
  }

  check() {
    this.unschedule();
    const input = this.input();
    if (!input.pattern) return;

    // A check still running for an older pattern would delay this one.
    if (this.busy) this.stopWorker();

    const state = {
      ...input,
      phase: "progress",
      message: this.loaded
        ? this.messagesValue.checking
        : this.messagesValue.loading,
    };
    this.state = state;
    this.busy = true;
    this.paint();

    try {
      // Relative to the page, so it works under a sub path such as /rubree/.
      this.worker ||= new Worker(
        new URL("recheck/worker.js", document.baseURI),
        { type: "module" },
      );
    } catch (error) {
      this.fail(state, error.message);
      return;
    }

    this.worker.onmessage = ({ data }) => {
      if (this.state !== state) return;
      this.busy = false;
      this.loaded = true;
      if (data.error) this.fail(state, data.error);
      else this.finish(state, data.diagnostics);
    };
    this.worker.onerror = () => {
      this.stopWorker();
      if (this.state === state) this.fail(state, this.messagesValue.loadFailed);
    };
    this.worker.postMessage({ source: state.pattern, flags: state.flags });
  }

  input() {
    const pattern =
      document.getElementById("regular_expression_expression")?.value || "";
    const options =
      document.getElementById("regular_expression_options")?.value || "";
    const flags = [..."imx"]
      .filter((flag) => options.toLowerCase().includes(flag))
      .join("");
    const literal = `/${pattern}/${flags}`;
    return { pattern, options, flags, literal, key: literal };
  }

  stopWorker() {
    this.worker?.terminate();
    this.worker = null;
    this.busy = false;
  }

  fail(state, message) {
    this.busy = false;
    state.phase = "failure";
    state.message = message;
    this.paint();
  }

  finish(state, diagnostics) {
    // The pattern changed meanwhile: do not run an attack string nobody wants.
    if (state.key !== this.input().key) {
      this.state = null;
      return;
    }

    this.last = state;
    state.phase = "result";
    state.diagnostics = diagnostics;
    if (diagnostics.attack) state.ruby = this.messagesValue.rubyRunning;
    this.paint();

    if (diagnostics.attack) this.verify(state, diagnostics.attack.string);
  }

  paint() {
    for (const tab of this.tabTargets) {
      const selected = tab.dataset.recheckNameParam === this.selected;
      tab.setAttribute("aria-selected", selected);
      tab.tabIndex = selected ? 0 : -1;
    }
    // Keep the box as tall as the diagram, so switching tabs does not jump.
    if (this.hasDiagramBoxTarget && this.diagramBoxTarget.offsetHeight) {
      this.diagramHeight = this.diagramBoxTarget.offsetHeight;
    }
    for (const panel of this.panelTargets) {
      panel.classList.toggle("hidden", panel.dataset.name !== this.selected);
    }
    if (!this.hasResultTarget) return;

    const { pattern, key } = this.input();
    const fresh = this.state?.key === key ? this.state : null;
    const done = fresh && fresh.phase !== "progress";
    const failed = fresh?.phase === "failure";
    // Until the new result arrives, the previous one stays, dimmed.
    const shown = !pattern || failed ? null : done ? fresh : this.last;

    this.emptyTarget.classList.toggle("hidden", Boolean(pattern));
    this.contentTarget.classList.toggle("hidden", !pattern);
    this.boxTarget.style.minHeight = `${this.diagramHeight || 0}px`;
    this.progressTarget.classList.toggle("hidden", !pattern || Boolean(done));
    this.failureTarget.classList.toggle("hidden", !failed);
    this.resultTarget.classList.toggle("hidden", !shown);
    this.resultTarget.classList.toggle("opacity-50", shown !== fresh);
    for (const element of this.checkedTargets) {
      element.classList.toggle("hidden", !shown && !failed);
    }

    this.progressTextTarget.textContent =
      fresh?.message || this.messagesValue.checking;
    if (failed) this.failureTextTarget.textContent = fresh.message;
    if (shown || failed) {
      this.shownLiteral = (shown || fresh).literal;
    }
    if (shown) this.paintResult(shown);
  }

  paintResult(state) {
    const { status, complexity, attack, hotspot, error } = state.diagnostics;
    // recheck cannot parse it: usually a pattern that is still being typed.
    const unreadable = status === "unknown" && error?.kind === "invalid";

    this.unreadableTarget.classList.toggle("hidden", !unreadable);
    this.verdictSectionTarget.classList.toggle("hidden", unreadable);
    this.statusTarget.textContent = this.verdict(status, complexity);
    this.statusTarget.dataset.status = status;
    this.statusIconTarget.textContent = this.icon(status, state.rubyStatus);
    this.detailTarget.textContent = error?.message || error?.kind || "";
    this.rubyIconTarget.classList.toggle(
      "hidden",
      state.rubyStatus !== "timed_out",
    );

    const hide = (elements, hidden) => {
      for (const element of elements)
        element.classList.toggle("hidden", hidden);
    };
    hide(this.attackSectionTargets, !attack);
    hide(this.hotspotSectionTargets, !hotspot?.length);
    hide(this.rubyTargets, !attack);
    if (attack) {
      this.attackTarget.textContent = attack.pattern;
      this.rubyTextTarget.textContent = state.ruby;
      this.rubyTextTarget.dataset.status = state.rubyStatus || "running";
      // Only a fast run can seem to contradict recheck.
      this.rubyNoteTarget.classList.toggle(
        "hidden",
        state.rubyStatus !== "completed",
      );
    }
    if (hotspot?.length) this.paintHotspot(state.pattern, hotspot);
  }

  // "Vulnerable (exponential)". The complexity "safe" says nothing more than
  // the status, so it is left out.
  verdict(status, complexity) {
    const messages = this.messagesValue;
    const verdict = messages[status] || status;
    const template = messages[complexity?.type];
    if (!template || complexity.type === status) return verdict;

    return messages.verdictWithComplexity
      .replace("%{verdict}", verdict)
      .replace(
        "%{complexity}",
        template
          .replace("%{summary}", complexity.summary)
          .replace("%{degree}", complexity.degree),
      );
  }

  // Red only when this Ruby cannot finish the attack string either.
  icon(status, rubyStatus) {
    if (status === "safe") return "✅";
    if (status !== "vulnerable") return "";
    return rubyStatus === "timed_out" ? "⛔" : "⚠️";
  }

  // Positions are code point offsets into the pattern.
  paintHotspot(pattern, hotspot) {
    const hot = new Set();
    for (const { start, end } of hotspot) {
      for (let index = start; index < end; index++) hot.add(index);
    }

    this.hotspotTarget.replaceChildren(
      ...Array.from(pattern).map((character, index) => {
        const node = document.createElement(hot.has(index) ? "mark" : "span");
        node.textContent = character;
        if (hot.has(index)) node.className = "bg-red-400/40 text-white";
        return node;
      }),
    );
  }

  async verify(state, attackString) {
    const messages = this.messagesValue;
    let message = messages.rubyFailed;
    try {
      // recheck reports an array of units for strings it cannot express.
      if (typeof attackString === "string") {
        const response = await fetch(this.verifyUrlValue, {
          method: "POST",
          headers: {
            "X-CSRF-Token":
              document.querySelector('meta[name="csrf-token"]')?.content || "",
          },
          // A form body: the Rails app in WASM does not parse JSON requests.
          body: new URLSearchParams({
            regular_expression: state.pattern,
            options: state.options,
            attack_string: attackString,
          }),
        });
        const body = await response.json();
        if (body.status === "completed") {
          state.rubyStatus = body.status;
          const template =
            body.elapsed_ms < 1
              ? messages.rubyCompletedUnder
              : messages.rubyCompleted;
          message = template
            .replace("%{length}", body.length.toLocaleString())
            .replace("%{ms}", Math.round(body.elapsed_ms));
        } else if (body.status === "timed_out") {
          state.rubyStatus = body.status;
          message = messages.rubyTimedOut;
        }
      }
    } catch (error) {
      console.warn("Failed to verify the attack string:", error);
    }

    state.ruby = message;
    if (this.state === state) this.paint();
  }
}
