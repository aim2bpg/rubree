import { Controller } from "@hotwired/stimulus";

// ReDoS check: recheck judges the pattern in a Web Worker, then Rubree runs the
// reported attack string on its own Ruby, which knows optimizations recheck
// does not model.
//
// The panel is inside the results frame, which is replaced on every input, so
// the chosen tab and the last check are kept here and painted back.
export default class extends Controller {
  static targets = [
    "tab",
    "panel",
    "empty",
    "idle",
    "checked",
    "literal",
    "progress",
    "progressText",
    "failure",
    "failureText",
    "result",
    "status",
    "detail",
    "attackSection",
    "attack",
    "hotspotSection",
    "hotspot",
    "ruby",
    "rubyText",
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
    this.stopWorker();
  }

  panelTargetConnected() {
    this.paint();
  }

  select({ params: { name } }) {
    this.selected = name;
    // Opening the tab checks a pattern that has not been checked yet.
    const input = this.input();
    if (name === "redos" && input.pattern && this.state?.key !== input.key) {
      this.check();
    } else {
      this.paint();
    }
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

  cancel() {
    this.stopWorker();
    this.state = null;
    this.paint();
  }

  // The Playground takes no input from outside, so have the pattern ready.
  copy() {
    navigator.clipboard
      ?.writeText(this.state.literal)
      .catch((error) => console.warn("Failed to copy pattern:", error));
  }

  check() {
    const input = this.input();
    if (!input.pattern) return;

    // A check still running for an older pattern would delay this one.
    if (this.busy) this.stopWorker();

    const state = {
      ...input,
      phase: "progress",
      message: this.worker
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
    for (const panel of this.panelTargets) {
      panel.classList.toggle("hidden", panel.dataset.name !== this.selected);
    }
    if (!this.hasResultTarget) return;

    const { pattern, key } = this.input();
    const state = this.state?.key === key ? this.state : null;
    const view = !pattern ? "empty" : state?.phase || "idle";

    this.emptyTarget.classList.toggle("hidden", view !== "empty");
    this.idleTarget.classList.toggle("hidden", view !== "idle");
    for (const element of this.checkedTargets) {
      element.classList.toggle("hidden", !state);
    }
    this.progressTarget.classList.toggle("hidden", view !== "progress");
    this.failureTarget.classList.toggle("hidden", view !== "failure");
    this.resultTarget.classList.toggle("hidden", view !== "result");
    if (!state) return;

    this.literalTarget.textContent = state.literal;
    if (view === "progress")
      this.progressTextTarget.textContent = state.message;
    if (view === "failure") this.failureTextTarget.textContent = state.message;
    if (view === "result") this.paintResult(state);
  }

  paintResult(state) {
    const { status, complexity, attack, hotspot, error } = state.diagnostics;

    this.statusTarget.textContent = this.messagesValue[status] || status;
    this.statusTarget.dataset.status = status;
    this.detailTarget.textContent =
      complexity?.summary || error?.message || error?.kind || "";

    this.attackSectionTarget.classList.toggle("hidden", !attack);
    this.hotspotSectionTarget.classList.toggle("hidden", !hotspot?.length);
    this.rubyTarget.classList.toggle("hidden", !attack);
    if (attack) {
      this.attackTarget.textContent = attack.pattern;
      this.rubyTextTarget.textContent = state.ruby;
    }
    if (hotspot?.length) this.paintHotspot(state.pattern, hotspot);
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
          message = messages.rubyCompleted
            .replace("%{length}", body.length.toLocaleString())
            .replace(
              "%{ms}",
              body.elapsed_ms < 1 ? "<1" : Math.round(body.elapsed_ms),
            );
        } else if (body.status === "timed_out") {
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
