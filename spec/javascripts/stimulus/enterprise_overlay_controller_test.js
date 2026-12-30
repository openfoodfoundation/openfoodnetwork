/**
 * @jest-environment jsdom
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
              data-enterprise-overlay-url-value="/enterprises/7/overlay">
        Fred's Farm
      </button>
    `;
  });

  it("asks for the overlay", () => {
    const listener = jest.fn();
    window.addEventListener("enterprise-overlay:open", listener);

    document.querySelector("button").click();

    expect(listener.mock.calls[0][0].detail).toEqual({ url: "/enterprises/7/overlay" });
    window.removeEventListener("enterprise-overlay:open", listener);
  });

  it("keeps the click from the elements around it", () => {
    const listener = jest.fn();
    document.body.addEventListener("click", listener);

    document.querySelector("button").click();

    expect(listener).not.toHaveBeenCalled();
    document.body.removeEventListener("click", listener);
  });
});
