/**
 * @jest-environment jsdom
 */

import "../../../app/webpacker/js/turbo_loading";

describe("turbo_loading", () => {
  const find = (id) => document.getElementById(id);
  const isLoading = (id = "frame") => find(id).getAttribute("data-loading") === "true";
  const nextTick = () => new Promise((resolve) => setTimeout(resolve, 0));

  const dispatch = (id, name, detail = {}) =>
    find(id).dispatchEvent(new CustomEvent(name, { bubbles: true, detail }));
  const submit = (id, submitter) =>
    dispatch(id, "turbo:submit-start", { formSubmission: { submitter } });
  const respondWith = async (responseHTML, contentType = "text/html; charset=utf-8") => {
    dispatch("form", "turbo:before-fetch-response", {
      fetchResponse: { responseHTML, contentType },
    });
    await nextTick();
  };

  beforeEach(() => {
    document.body.innerHTML = `
      <turbo-frame id="frame" target="_top">
        <form id="form" data-turbo-frame="_self"></form>
        <form id="page-form">
          <button id="frame-button" data-turbo-frame="_self"></button>
        </form>
        <a id="link" href="/">Link</a>
      </turbo-frame>
      <turbo-frame id="other-frame"></turbo-frame>
      <form id="outside-form" data-turbo-frame="other-frame"></form>
      <form id="plain-form"></form>`;
  });

  describe("starting", () => {
    it("marks the frame when it's loading", () => {
      dispatch("frame", "turbo:before-fetch-request");
      expect(isLoading()).toBe(true);
    });

    it("ignores requests from links within the frame", () => {
      dispatch("link", "turbo:before-fetch-request");
      expect(isLoading()).toBe(false);
    });

    it("marks the parent frame of a submitted form", () => {
      submit("form");
      expect(isLoading()).toBe(true);
      expect(isLoading("other-frame")).toBe(false);
    });

    it("marks the frame targeted by a form", () => {
      submit("outside-form");
      expect(isLoading("other-frame")).toBe(true);
      expect(isLoading()).toBe(false);
    });

    it("marks the frame targeted by the submit button", () => {
      submit("page-form", find("frame-button"));
      expect(isLoading()).toBe(true);
    });

    it.each(["page-form", "plain-form"])("ignores %s, which loads the whole page", (id) => {
      submit(id);
      expect(document.querySelector("[data-loading]")).toBe(null);
    });
  });

  describe("while loading", () => {
    beforeEach(() => submit("form"));

    it("keeps loading after the response has arrived, until rendered", async () => {
      await respondWith(Promise.resolve("<html></html>"));
      dispatch("form", "turbo:submit-end", { success: true });
      expect(isLoading()).toBe(true);

      const render = jest.fn(() => expect(isLoading()).toBe(true));
      const detail = { render };
      dispatch("frame", "turbo:before-frame-render", detail);
      expect(isLoading()).toBe(true);

      const newFrame = document.createElement("turbo-frame");
      detail.render(find("frame"), newFrame);
      expect(render).toHaveBeenCalledWith(find("frame"), newFrame);
      expect(isLoading()).toBe(false);
    });

    it("keeps loading when the request was replaced by a newer one", async () => {
      await respondWith(Promise.reject(new DOMException("Aborted", "AbortError")));
      expect(isLoading()).toBe(true);
    });

    it("stops when the frame is missing from the response", () => {
      dispatch("frame", "turbo:frame-missing");
      expect(isLoading()).toBe(false);
    });

    it("stops when the request fails", () => {
      dispatch("form", "turbo:fetch-request-error");
      expect(isLoading()).toBe(false);
    });

    it("stops when the submission ends with an error", () => {
      dispatch("form", "turbo:submit-end", { success: false, error: new Error() });
      expect(isLoading()).toBe(false);
    });

    it("stops when the connection drops midway", async () => {
      await respondWith(Promise.reject(new TypeError("network error")));
      expect(isLoading()).toBe(false);
    });

    it("stops when the response is empty", async () => {
      await respondWith(Promise.resolve(undefined));
      expect(isLoading()).toBe(false);
    });

    it("stops when the response is a Turbo Stream", async () => {
      await respondWith(
        Promise.resolve("<turbo-stream></turbo-stream>"),
        "text/vnd.turbo-stream.html",
      );
      expect(isLoading()).toBe(false);
    });

    it("is cleared from a page restored from the cache", () => {
      const newBody = document.body.cloneNode(true);
      document.dispatchEvent(new CustomEvent("turbo:before-render", { detail: { newBody } }));
      expect(newBody.querySelector("[data-loading]")).toBe(null);
    });
  });
});
