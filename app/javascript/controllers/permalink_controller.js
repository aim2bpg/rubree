import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = [
    "button",
    "pattern",
    "test",
    "options",
    "substitution",
    "escapes",
  ];

  connect() {
    // Only the form instance restores state; the share button and the locale
    // toggle use this controller for their click actions.
    if (this.element.tagName !== "FORM") return;

    // Opening a permalink in a tab that already shows the app only changes the
    // fragment, so the page is not reloaded.
    this.boundLoadFromUrl = this.loadFromUrl.bind(this);
    window.addEventListener("hashchange", this.boundLoadFromUrl);
    this.loadFromUrl();
  }

  disconnect() {
    if (this.boundLoadFromUrl) {
      window.removeEventListener("hashchange", this.boundLoadFromUrl);
    }
  }

  // The data lives in the fragment (#p=), which browsers never send to the
  // server. Links shared before that used the query string (?p=).
  loadFromUrl() {
    const encodedData =
      new URLSearchParams(window.location.hash.slice(1)).get("p") ||
      new URLSearchParams(window.location.search).get("p");

    if (!encodedData || encodedData.trim() === "") return;

    try {
      // Decode URL-safe base64
      let base64 = encodedData.replace(/-/g, "+").replace(/_/g, "/");
      while (base64.length % 4) {
        base64 += "=";
      }

      // UTF-8 safe decode
      const binary = atob(base64);
      const bytes = Uint8Array.from(binary, (c) => c.charCodeAt(0));
      const decoded = new TextDecoder().decode(bytes);
      const data = JSON.parse(decoded);

      // Map short keys to full names
      const mapping = {
        r: "pattern",
        t: "test",
        o: "options",
        s: "substitution",
        e: "escapes",
      };
      const fullData = {};
      for (const [key, value] of Object.entries(data)) {
        fullData[mapping[key] || key] = value;
      }

      // Find form fields by ID if targets not available
      const patternField = this.hasPatternTarget
        ? this.patternTarget
        : document.getElementById("regular_expression_expression");
      const testField = this.hasTestTarget
        ? this.testTarget
        : document.getElementById("regular_expression_test_string");
      const optionsField = this.hasOptionsTarget
        ? this.optionsTarget
        : document.getElementById("regular_expression_options");
      const substitutionField = this.hasSubstitutionTarget
        ? this.substitutionTarget
        : document.getElementById("regular_expression_substitution");

      // Empty the fields the link does not carry, so nothing is left over from
      // what was on screen before.
      if (patternField) patternField.value = fullData.pattern || "";
      if (testField) testField.value = fullData.test || "";
      if (optionsField) optionsField.value = fullData.options || "";
      if (substitutionField) {
        substitutionField.value = fullData.substitution || "";
      }
      const escapesField = document.getElementById(
        "regular_expression_interpret_escapes",
      );
      if (escapesField) escapesField.checked = Boolean(fullData.escapes);

      // Trigger form submission
      const form = document.querySelector(
        'form[data-controller*="regexp-form"]',
      );
      if (form?.requestSubmit) {
        setTimeout(() => form.requestSubmit(), 100);
      }
    } catch (e) {
      console.error("Failed to load permalink:", e);
    }
  }

  share(event) {
    event.preventDefault();

    // Find form fields by ID if targets not available
    const patternField = this.hasPatternTarget
      ? this.patternTarget
      : document.getElementById("regular_expression_expression");
    const testField = this.hasTestTarget
      ? this.testTarget
      : document.getElementById("regular_expression_test_string");
    const optionsField = this.hasOptionsTarget
      ? this.optionsTarget
      : document.getElementById("regular_expression_options");
    const substitutionField = this.hasSubstitutionTarget
      ? this.substitutionTarget
      : document.getElementById("regular_expression_substitution");

    const data = {};
    if (patternField?.value) data.r = patternField.value;
    if (testField?.value) data.t = testField.value;
    if (optionsField?.value) data.o = optionsField.value;
    if (substitutionField?.value) data.s = substitutionField.value;
    if (
      document.getElementById("regular_expression_interpret_escapes")?.checked
    )
      data.e = 1;

    if (Object.keys(data).length === 0) return;

    try {
      const json = JSON.stringify(data);
      const bytes = new TextEncoder().encode(json);
      const binary = String.fromCharCode(...bytes);
      const base64 = btoa(binary);
      const urlSafe = base64
        .replace(/\+/g, "-")
        .replace(/\//g, "_")
        .replace(/=/g, "");

      const url = new URL(window.location.origin + window.location.pathname);
      url.hash = `p=${urlSafe}`;

      navigator.clipboard.writeText(url.toString()).then(
        () => this.showTooltip(url.toString()),
        () => prompt("Copy this URL:", url.toString()),
      );
    } catch (e) {
      console.error("Failed to generate permalink:", e);
    }
  }

  // The server builds the locale link and never sees the fragment.
  keepFragment(event) {
    const link = event.currentTarget;
    const url = new URL(link.href);
    url.hash = window.location.hash;
    link.href = url.toString();
  }

  showTooltip(url) {
    if (!this.hasButtonTarget) return;

    // Shorten URL for display
    const maxLength = 60;
    let displayUrl = url;
    if (url.length > maxLength) {
      const start = url.substring(0, 35);
      const end = url.substring(url.length - 20);
      displayUrl = `${start}...${end}`;
    }

    // Get localized message from data attribute
    const message = this.buttonTarget.dataset.copiedMessage;
    if (!message) return;

    const tooltip = document.createElement("div");
    tooltip.innerHTML = `${message}<br><span class="font-mono text-xs">${displayUrl}</span>`;
    tooltip.className =
      "absolute top-full mt-2 left-1/2 -translate-x-1/2 bg-gray-800 text-white text-xs px-3 py-2 rounded whitespace-nowrap pointer-events-none shadow-lg border border-gray-700";

    this.buttonTarget.style.position = "relative";
    this.buttonTarget.appendChild(tooltip);

    setTimeout(() => tooltip.remove(), 3000);
  }
}
