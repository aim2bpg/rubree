import { Controller } from "@hotwired/stimulus";

// Carries the editor over a language switch. Session storage stays in the tab,
// so what was typed does not end up in the URL or in the browser history.
const SWITCH_KEY = "rubree:locale-switch";

export default class extends Controller {
  static targets = ["button"];

  connect() {
    // Only the form instance restores state; the share button and the locale
    // toggle use this controller for their click actions.
    if (this.element.tagName !== "FORM") return;

    // Opening a permalink in a tab that already shows the app only changes the
    // fragment, so the page is not reloaded.
    this.boundLoadFromUrl = this.loadFromUrl.bind(this);
    window.addEventListener("hashchange", this.boundLoadFromUrl);

    // What was on screen is newer than the link the page was opened with.
    const carried = this.takeCarriedData();
    if (carried) this.applyData(carried);
    else this.loadFromUrl();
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

      this.applyData(data);
    } catch (e) {
      console.error("Failed to load permalink:", e);
    }
  }

  applyData(data) {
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

    // Empty the fields the data does not carry, so nothing is left over from
    // what was on screen before.
    const fields = this.fields();
    if (fields.pattern) fields.pattern.value = fullData.pattern || "";
    if (fields.test) fields.test.value = fullData.test || "";
    if (fields.options) fields.options.value = fullData.options || "";
    if (fields.substitution) {
      fields.substitution.value = fullData.substitution || "";
    }
    if (fields.escapes) fields.escapes.checked = Boolean(fullData.escapes);

    // Trigger form submission
    const form = document.querySelector('form[data-controller*="regexp-form"]');
    if (form?.requestSubmit) {
      setTimeout(() => form.requestSubmit(), 100);
    }
  }

  // The share button and the locale link use this controller outside the form,
  // so the fields are looked up by id.
  fields() {
    const byId = (id) => document.getElementById(id);
    return {
      pattern: byId("regular_expression_expression"),
      test: byId("regular_expression_test_string"),
      options: byId("regular_expression_options"),
      substitution: byId("regular_expression_substitution"),
      escapes: byId("regular_expression_interpret_escapes"),
    };
  }

  collectData() {
    const fields = this.fields();
    const data = {};
    if (fields.pattern?.value) data.r = fields.pattern.value;
    if (fields.test?.value) data.t = fields.test.value;
    if (fields.options?.value) data.o = fields.options.value;
    if (fields.substitution?.value) data.s = fields.substitution.value;
    if (fields.escapes?.checked) data.e = 1;
    return data;
  }

  takeCarriedData() {
    try {
      const saved = sessionStorage.getItem(SWITCH_KEY);
      sessionStorage.removeItem(SWITCH_KEY);
      return saved ? JSON.parse(saved) : null;
    } catch (e) {
      console.error("Failed to restore the editor:", e);
      return null;
    }
  }

  share(event) {
    event.preventDefault();

    const data = this.collectData();

    if (Object.keys(data).length === 0) return;

    try {
      const json = JSON.stringify(data);
      const bytes = new TextEncoder().encode(json);
      // In chunks: spreading a long input into one call overflows the stack.
      let binary = "";
      for (let i = 0; i < bytes.length; i += 0x8000) {
        binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
      }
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

  // The server builds the locale link and never sees the fragment or the form.
  keepState(event) {
    // A modified click opens another tab; this one must not restore later.
    const opensHere =
      event.button === 0 &&
      !(event.metaKey || event.ctrlKey || event.shiftKey || event.altKey);
    if (opensHere) {
      try {
        sessionStorage.setItem(SWITCH_KEY, JSON.stringify(this.collectData()));
      } catch (e) {
        console.error("Failed to keep the editor:", e);
      }
    }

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
