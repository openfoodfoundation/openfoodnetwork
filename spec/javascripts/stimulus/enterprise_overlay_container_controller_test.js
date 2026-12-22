/**
 * @jest-environment jsdom
 * @jest-environment-options {"url": "http://www.example.com/fred/products/1"}
 */

import { Application } from "stimulus";
import enterprise_overlay_container_controller from "controllers/enterprise_overlay_container_controller";

describe("EnterpriseOverlayContainerController", () => {
  beforeAll(() => {
    const application = Application.start();
    application.register("enterprise-overlay-container", enterprise_overlay_container_controller);
  });

  beforeEach(() => {
    document.body.innerHTML = `
      <div id="enterprise-overlay-container" data-controller="enterprise-overlay-container"
           data-action="enterprise-overlay:open@window->enterprise-overlay-container#open"></div>
    `;
    global.fetch = jest.fn(() =>
      Promise.resolve({ ok: true, text: () => Promise.resolve("<p>About Fred</p>") }),
    );
  });

  afterEach(() => {
    window.history.replaceState(null, "", "/fred/products/1");
  });

  const openAndWait = async () => {
    window.dispatchEvent(
      new CustomEvent("enterprise-overlay:open", { detail: { url: "/enterprises/7/overlay" } }),
    );
    await new Promise((resolve) => setTimeout(resolve));
  };

  it("shows the overlay", async () => {
    await openAndWait();

    const [url] = global.fetch.mock.calls[0];
    expect(url.toString()).toBe("http://www.example.com/enterprises/7/overlay");
    expect(document.getElementById("enterprise-overlay-container").innerHTML).toBe(
      "<p>About Fred</p>",
    );
  });

  it("closes other modals first", async () => {
    const listener = jest.fn();
    window.addEventListener("modal:close", listener);

    await openAndWait();

    expect(listener).toHaveBeenCalled();
    window.removeEventListener("modal:close", listener);
  });

  it("tells an embedded shopfront", async () => {
    window.history.replaceState(null, "", "/fred/products/1?embedded_shopfront=true");

    await openAndWait();

    const [url] = global.fetch.mock.calls[0];
    expect(url.searchParams.get("embedded_shopfront")).toBe("true");
  });

  it("shows nothing when the overlay can't be found", async () => {
    global.fetch = jest.fn(() => Promise.resolve({ ok: false }));

    await openAndWait();

    expect(document.getElementById("enterprise-overlay-container").innerHTML).toBe("");
  });
});
