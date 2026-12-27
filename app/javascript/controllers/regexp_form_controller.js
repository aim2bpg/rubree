import { Controller } from "@hotwired/stimulus";

const ESCAPES_KEY = "interpretEscapes";
// The sequences RegularExpression#decoded_test_string converts.
const ESCAPE_SEQUENCE =
  /\\(\\|n|t|r|f|v|a|e|0|x[0-9a-fA-F]{2}|u\{[0-9a-fA-F]+\}|u[0-9a-fA-F]{4})/;

export default class extends Controller {
  connect() {
    // Before the permalink controller, which is listed after this one: what a
    // link or a language switch carries wins over the remembered choice.
    this.restoreEscapes();
    this.showEscapesToggle();

    this.boundShowLoading = this.showLoading.bind(this);
    this.boundHideLoading = this.hideLoading.bind(this);
    this.boundHideLoadingOnRender = this.hideLoadingOnRender.bind(this);
    this.loadingTimeout = null;

    this.element.addEventListener("turbo:submit-start", this.boundShowLoading);
    this.element.addEventListener("turbo:submit-end", this.boundHideLoading);

    // Listen at document level for turbo frame render
    document.addEventListener(
      "turbo:frame-render",
      this.boundHideLoadingOnRender,
    );
  }

  disconnect() {
    this.element.removeEventListener(
      "turbo:submit-start",
      this.boundShowLoading,
    );
    this.element.removeEventListener("turbo:submit-end", this.boundHideLoading);
    document.removeEventListener(
      "turbo:frame-render",
      this.boundHideLoadingOnRender,
    );
    if (this.loadingTimeout) {
      clearTimeout(this.loadingTimeout);
    }
  }

  // Only a click changes what is remembered: links and examples set the box
  // for their own content.
  rememberEscapes({ target }) {
    localStorage.setItem(ESCAPES_KEY, target.checked);
  }

  restoreEscapes() {
    const box = document.getElementById("regular_expression_interpret_escapes");
    if (box) box.checked = localStorage.getItem(ESCAPES_KEY) === "true";
  }

  // The checkbox is offered when the test string has something to interpret,
  // and stays while it is checked, so that its effect is never hidden.
  showEscapesToggle() {
    const box = document.getElementById("regular_expression_interpret_escapes");
    const text = document.getElementById("regular_expression_test_string");
    const useful = box?.checked || ESCAPE_SEQUENCE.test(text?.value || "");
    document
      .getElementById("interpret-escapes-toggle")
      ?.classList.toggle("invisible", !useful);
  }

  submit() {
    this.showEscapesToggle();
    clearTimeout(this.timeout);

    this.timeout = setTimeout(() => {
      this.element.requestSubmit();
    }, 200);
  }

  showLoading() {
    this.showEscapesToggle();

    // Delay showing the loading spinner by 300ms
    // to avoid flickering on fast responses
    this.loadingTimeout = setTimeout(() => {
      const overlay = document.getElementById("loading-overlay");
      if (overlay) {
        overlay.classList.remove("hidden");
      }
    }, 300);
  }

  hideLoading() {
    // Cancel the delayed show if it hasn't fired yet
    if (this.loadingTimeout) {
      clearTimeout(this.loadingTimeout);
      this.loadingTimeout = null;
    }

    const overlay = document.getElementById("loading-overlay");
    if (overlay) {
      overlay.classList.add("hidden");
    }
  }

  hideLoadingOnRender(event) {
    if (event.target.id === "regexp") {
      this.hideLoading();
    }
  }
}
