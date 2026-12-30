import { Controller } from "stimulus";

// Shows the overlay about an enterprise, fetched from the URL of an `enterprise-overlay:open`
// event. See EnterpriseOverlayComponent.
//
// Buttons send the event with enterprise_overlay_controller.js, and the AngularJS pages with
// the EnterpriseOverlay service. The overlay opens itself.
export default class extends Controller {
  async open(event) {
    this.abortController?.abort();
    this.abortController = new AbortController();

    // Close any other modal first.
    window.dispatchEvent(new Event("modal:close"));

    try {
      const response = await fetch(this.overlayUrl(event.detail.url), {
        headers: { Accept: "text/html" },
        credentials: "same-origin",
        signal: this.abortController.signal,
      });
      if (!response.ok) return;

      this.element.innerHTML = await response.text();
    } catch (error) {
      if (error.name !== "AbortError") throw error;
    }
  }

  disconnect() {
    this.abortController?.abort();
  }

  // private

  // Shops embedded in another site open other shops in a new tab.
  overlayUrl(path) {
    const url = new URL(path, window.location.href);
    if (new URLSearchParams(window.location.search).get("embedded_shopfront") === "true") {
      url.searchParams.set("embedded_shopfront", "true");
    }
    return url;
  }
}
