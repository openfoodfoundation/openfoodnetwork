import { Controller } from "stimulus";

// Opens the overlay about an enterprise, like a producer named on a product page.
// See EnterpriseOverlayComponent.
//
// The overlay shows in the page's #enterprise-overlay-container and opens itself.
export default class extends Controller {
  static values = { url: String };

  async open(event) {
    event.preventDefault();

    const container = document.getElementById("enterprise-overlay-container");
    if (!container) return;

    this.abortController?.abort();
    this.abortController = new AbortController();

    // Close any other modal first.
    window.dispatchEvent(new Event("modal:close"));

    try {
      const response = await fetch(this.overlayUrl(), {
        headers: { Accept: "text/html" },
        credentials: "same-origin",
        signal: this.abortController.signal,
      });
      if (!response.ok) return;

      container.innerHTML = await response.text();
    } catch (error) {
      if (error.name !== "AbortError") throw error;
    }
  }

  disconnect() {
    this.abortController?.abort();
  }

  // private

  // Shops embedded in another site open other shops in a new tab.
  overlayUrl() {
    const url = new URL(this.urlValue, window.location.href);
    if (new URLSearchParams(window.location.search).get("embedded_shopfront") === "true") {
      url.searchParams.set("embedded_shopfront", "true");
    }
    return url;
  }
}
