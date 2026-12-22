/**
 * @jest-environment jsdom
 */

import { Application } from "stimulus";
import loading_controller from "controllers/loading_controller";

// Jest can't load this ES module, which is imported by ApplicationController
jest.mock("stimulus_reflex", () => ({ register: jest.fn() }));

describe("LoadingController", () => {
  let application;

  const frame = () => document.getElementById("frame");
  const form = () => document.getElementById("form");
  const overlay = () => document.getElementById("overlay");
  const isHidden = () => overlay().classList.contains("hidden");
  const nextTick = () => new Promise((resolve) => setTimeout(resolve, 0));

  const dispatch = (target, name, detail = {}) =>
    target.dispatchEvent(new CustomEvent(name, { bubbles: true, detail }));
  const respondWith = async (responseHTML) => {
    dispatch(form(), "turbo:before-fetch-response", { fetchResponse: { responseHTML } });
    await nextTick();
  };

  beforeEach(async () => {
    document.body.innerHTML = `
      <turbo-frame id="frame" data-controller="loading"
        data-action="turbo:submit-start->loading#showLoading
                     turbo:before-fetch-request->loading#showForFrame
                     turbo:before-fetch-response->loading#hideIfUnreadable
                     turbo:fetch-request-error->loading#hideLoading
                     turbo:frame-missing->loading#hideLoading">
        <div id="overlay" data-loading-target="overlay"></div>
        <form id="form"></form>
        <a id="link" href="/">Link</a>
      </turbo-frame>`;

    application = Application.start();
    application.register("loading", loading_controller);
    await nextTick();
  });

  afterEach(() => {
    application.stop();
    document.body.innerHTML = "";
  });

  it("hides an overlay restored from the cache", () => {
    expect(isHidden()).toBe(true);
  });

  it("shows the overlay when a form is submitted", () => {
    dispatch(form(), "turbo:submit-start");
    expect(isHidden()).toBe(false);
  });

  it("shows the overlay when the frame itself is loading", () => {
    dispatch(frame(), "turbo:before-fetch-request");
    expect(isHidden()).toBe(false);
  });

  it("ignores requests from links within the frame", () => {
    dispatch(document.getElementById("link"), "turbo:before-fetch-request");
    expect(isHidden()).toBe(true);
  });

  describe("while loading", () => {
    beforeEach(() => dispatch(form(), "turbo:submit-start"));

    it("stays visible after the response has arrived", async () => {
      await respondWith(Promise.resolve("<html></html>"));
      dispatch(form(), "turbo:submit-end", { success: true });
      expect(isHidden()).toBe(false);
    });

    it("stays visible when the request was replaced by a newer one", async () => {
      await respondWith(Promise.reject(new DOMException("Aborted", "AbortError")));
      expect(isHidden()).toBe(false);
    });

    it("hides when the connection drops midway", async () => {
      await respondWith(Promise.reject(new TypeError("network error")));
      expect(isHidden()).toBe(true);
    });

    it("hides when the response is empty", async () => {
      await respondWith(Promise.resolve(undefined));
      expect(isHidden()).toBe(true);
    });

    it.each(["turbo:fetch-request-error", "turbo:frame-missing"])("hides on %s", (name) => {
      dispatch(form(), name);
      expect(isHidden()).toBe(true);
    });
  });
});
