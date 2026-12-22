import ApplicationController from "./application_controller";

export default class extends ApplicationController {
  static targets = ["overlay"];

  connect() {
    super.connect();

    // Turbo may have cached the page while the overlay was visible (browser back button)
    this.hideLoading();
  }

  hideLoading = () => {
    this.overlayTarget.classList.add("hidden");
  };

  showLoading = () => {
    this.overlayTarget.classList.remove("hidden");
  };

  // Requests from elements within the frame bubble up here too (e.g. prefetching a link)
  showForFrame(event) {
    if (event.target === this.element) this.showLoading();
  }

  // Turbo does not send an event if the response is empty or the connection drops midway
  async hideIfUnreadable(event) {
    try {
      const html = await event.detail.fetchResponse.responseHTML;
      if (!html) this.hideLoading();
    } catch (error) {
      // An aborted request was replaced by a newer one, which is still loading
      if (error.name !== "AbortError") this.hideLoading();
    }
  }
}
