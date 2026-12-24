// Sets data-loading="true" on a Turbo Frame until its new content is rendered.
// Turbo's own aria-busy is removed earlier, as soon as the response headers arrive.

// The form or frame making a request => the frame being loaded
const loadingFrames = new WeakMap();

// A form can load a different frame, or the whole page ("_top")
const findFrame = (form, submitter) => {
  const parent = form.closest("turbo-frame");
  const id =
    submitter?.getAttribute("data-turbo-frame") ||
    form.getAttribute("data-turbo-frame") ||
    parent?.getAttribute("target") ||
    "_self";

  return id === "_self" ? parent : document.querySelector(`turbo-frame[id="${id}"]`);
};

const startLoading = (element, frame) => {
  if (!frame) return;

  loadingFrames.set(element, frame);
  frame.setAttribute("data-loading", "true");
};

const stopLoading = (element) => {
  loadingFrames.get(element)?.removeAttribute("data-loading");
};

document.addEventListener("turbo:submit-start", ({ target, detail }) => {
  startLoading(target, findFrame(target, detail.formSubmission.submitter));
});

// Requests from elements within the frame bubble up here too (e.g. prefetching a link)
document.addEventListener("turbo:before-fetch-request", ({ target }) => {
  if (target.localName === "turbo-frame") startLoading(target, target);
});

// Stop as soon as the content is replaced. Turbo sends turbo:frame-render a few repaints later,
// and until then the overlay would cover the new content.
document.addEventListener("turbo:before-frame-render", ({ target, detail }) => {
  const { render } = detail;

  detail.render = (currentElement, newElement) => {
    render(currentElement, newElement);
    target.removeAttribute("data-loading");
  };
});

// The frame won't be rendered in the following cases

document.addEventListener("turbo:frame-missing", ({ target }) => {
  target.removeAttribute("data-loading");
});

document.addEventListener("turbo:fetch-request-error", ({ target }) => stopLoading(target));

document.addEventListener("turbo:submit-end", ({ target, detail }) => {
  if (detail.error) stopLoading(target);
});

document.addEventListener("turbo:before-fetch-response", async ({ target, detail }) => {
  const { fetchResponse } = detail;

  if (fetchResponse.contentType?.startsWith("text/vnd.turbo-stream")) {
    stopLoading(target);
    return;
  }

  // Turbo does not send an event if the response is empty or the connection drops midway
  try {
    const html = await fetchResponse.responseHTML;
    if (!html) stopLoading(target);
  } catch (error) {
    // An aborted request was replaced by a newer one, which is still loading
    if (error.name !== "AbortError") stopLoading(target);
  }
});

// Turbo may have cached the page while a frame was loading (browser back button)
document.addEventListener("turbo:before-render", ({ detail }) => {
  detail.newBody
    .querySelectorAll("turbo-frame[data-loading]")
    .forEach((frame) => frame.removeAttribute("data-loading"));
});
