// Runs recheck off the main thread. Built separately from the app bundle (see
// "build:recheck" in package.json) so that it is downloaded only when used and
// stays out of app.wasm.
import { check } from "recheck/lib/browser";

self.onmessage = async ({ data: { source, flags } }) => {
  try {
    const diagnostics = await check(source, flags, {
      dialect: "ruby",
      timeout: 10000,
    });
    self.postMessage({ diagnostics });
  } catch (error) {
    self.postMessage({ error: String(error?.message || error) });
  }
};
