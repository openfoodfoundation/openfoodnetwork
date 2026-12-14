/**
 * @jest-environment jsdom
 * @jest-environment-options {"url": "http://www.example.com/fred/products/1"}
 */

import { Application } from "stimulus";
import enterprise_overlay_controller from "controllers/enterprise_overlay_controller";

describe("EnterpriseOverlayController", () => {
  beforeAll(() => {
    const application = Application.start();
    application.register("enterprise-overlay", enterprise_overlay_controller);
  });

  beforeEach(() => {
    document.body.innerHTML = `
      <button data-controller="enterprise-overlay" data-action="enterprise-overlay#open"
              data-enterprise-overlay-url-value="/enterprises/freds-farm/overlay">
        Fred's Farm
      </button>
      <div id="enterprise-overlay-container"></div>
    `;
    global.fetch = jest.fn(() =>
      Promise.resolve({ ok: true, text: () => Promise.resolve("<p>About Fred</p>") }),
    );
  });

  afterEach(() => {
    window.history.replaceState(null, "", "/fred/products/1");
  });

  const clickAndWait = async () => {
    document.querySelector("button").click();
    await new Promise((resolve) => setTimeout(resolve));
  };

  it("shows the overlay in its container", async () => {
    await clickAndWait();

    const [url] = global.fetch.mock.calls[0];
    expect(url.toString()).toBe("http://www.example.com/enterprises/freds-farm/overlay");
    expect(document.getElementById("enterprise-overlay-container").innerHTML).toBe(
      "<p>About Fred</p>",
    );
  });

  it("closes other modals first", async () => {
    const listener = jest.fn();
    window.addEventListener("modal:close", listener);

    await clickAndWait();

    expect(listener).toHaveBeenCalled();
    window.removeEventListener("modal:close", listener);
  });

  it("tells an embedded shopfront", async () => {
    window.history.replaceState(null, "", "/fred/products/1?embedded_shopfront=true");

    await clickAndWait();

    const [url] = global.fetch.mock.calls[0];
    expect(url.searchParams.get("embedded_shopfront")).toBe("true");
  });

  it("shows nothing when the overlay can't be found", async () => {
    global.fetch = jest.fn(() => Promise.resolve({ ok: false }));

    await clickAndWait();

    expect(document.getElementById("enterprise-overlay-container").innerHTML).toBe("");
  });
});
