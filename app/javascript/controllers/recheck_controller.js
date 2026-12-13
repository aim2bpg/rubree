import { Controller } from "@hotwired/stimulus";

// ReDoS check: recheck judges the pattern in a Web Worker, then Rubree runs the
// reported attack string on its own Ruby, which knows optimizations recheck
// does not model.
export default class extends Controller {
  static targets = [
    "dialog",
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
    "copyLabel",
  ];

  static values = {
    verifyUrl: String,
    messages: Object,
  };

  disconnect() {
    this.stopWorker();
  }

  open(event) {
    event.preventDefault();

    const pattern = document.getElementById(
      "regular_expression_expression",
    )?.value;
    if (!pattern) return;

    this.pattern = pattern;
    this.options =
      document.getElementById("regular_expression_options")?.value || "";
    this.flags = [..."imx"]
      .filter((flag) => this.options.toLowerCase().includes(flag))
      .join("");
    this.literalTarget.textContent = `/${pattern}/${this.flags}`;
    this.copyLabelTarget.textContent = this.messagesValue.copy;

    this.dialogTarget.showModal();
    this.check();
  }

  close() {
    this.dialogTarget.close();
  }

  // A click on the backdrop lands on the dialog element itself.
  backdropClose(event) {
    if (event.target === this.dialogTarget) this.close();
  }

  // Also runs when the dialog is closed with the Escape key.
  closed() {
    this.run = null;
    if (this.busy) this.stopWorker();
  }

  cancel() {
    this.close();
  }

  copy() {
    navigator.clipboard?.writeText(this.literalTarget.textContent).then(
      () => {
        this.copyLabelTarget.textContent = this.messagesValue.copied;
      },
      (error) => console.warn("Failed to copy pattern:", error),
    );
  }

  check() {
    const run = {};
    this.run = run;
    this.busy = true;
    this.show(this.progressTarget);
    this.progressTextTarget.textContent = this.worker
      ? this.messagesValue.checking
      : this.messagesValue.loading;

    try {
      // Relative to the page, so it works under a sub path such as /rubree/.
      this.worker ||= new Worker(
        new URL("recheck/worker.js", document.baseURI),
        { type: "module" },
      );
    } catch (error) {
      this.fail(error.message);
      return;
    }

    this.worker.onmessage = ({ data }) => {
      if (this.run !== run) return;
      this.busy = false;
      if (data.error) this.fail(data.error);
      else this.render(data.diagnostics, run);
    };
    this.worker.onerror = () => {
      this.stopWorker();
      if (this.run === run) this.fail(this.messagesValue.loadFailed);
    };
    this.worker.postMessage({ source: this.pattern, flags: this.flags });
  }

  stopWorker() {
    this.worker?.terminate();
    this.worker = null;
    this.busy = false;
  }

  show(section) {
    for (const target of [
      this.progressTarget,
      this.failureTarget,
      this.resultTarget,
    ]) {
      target.classList.toggle("hidden", target !== section);
    }
  }

  fail(message) {
    this.busy = false;
    this.failureTextTarget.textContent = message;
    this.show(this.failureTarget);
  }

  render(diagnostics, run) {
    const { status, complexity, attack, hotspot, error } = diagnostics;
    const messages = this.messagesValue;

    this.statusTarget.textContent = messages[status] || status;
    this.statusTarget.dataset.status = status;
    this.detailTarget.textContent =
      complexity?.summary || error?.message || error?.kind || "";

    this.attackSectionTarget.classList.toggle("hidden", !attack);
    this.hotspotSectionTarget.classList.toggle("hidden", !hotspot?.length);
    this.rubyTarget.classList.toggle("hidden", !attack);
    if (attack) this.attackTarget.textContent = attack.pattern;
    if (hotspot?.length) this.renderHotspot(hotspot);
    this.show(this.resultTarget);

    if (attack) this.verify(attack.string, run);
  }

  // Positions are code point offsets into the pattern.
  renderHotspot(hotspot) {
    const characters = Array.from(this.pattern);
    const hot = new Set();
    for (const { start, end } of hotspot) {
      for (let index = start; index < end; index++) hot.add(index);
    }

    this.hotspotTarget.replaceChildren(
      ...characters.map((character, index) => {
        const node = document.createElement(hot.has(index) ? "mark" : "span");
        node.textContent = character;
        if (hot.has(index)) node.className = "bg-red-400/40 text-white";
        return node;
      }),
    );
  }

  async verify(attackString, run) {
    const messages = this.messagesValue;
    this.rubyTextTarget.textContent = messages.rubyRunning;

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
            regular_expression: this.pattern,
            options: this.options,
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

    if (this.run === run) this.rubyTextTarget.textContent = message;
  }
}
