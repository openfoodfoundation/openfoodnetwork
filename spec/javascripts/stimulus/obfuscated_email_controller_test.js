/**
 * @jest-environment jsdom
 */

import { Application } from "stimulus";
import { locationHref } from "js/window_location_wrapper";
import obfuscated_email_controller from "enterprise_overlay_component/obfuscated_email_controller";

jest.mock("js/window_location_wrapper");

describe("ObfuscatedEmailController", () => {
  beforeAll(() => {
    const application = Application.start();
    application.register("obfuscated-email", obfuscated_email_controller);
  });

  beforeEach(() => {
    document.body.innerHTML = `
      <a href="#" data-controller="obfuscated-email" data-action="obfuscated-email#open"
         data-obfuscated-email-reversed-value="gro.elpmaxe@derf">
        <span class="email">gro.elpmaxe@derf</span>
      </a>
    `;
  });

  it("writes to the address the right way round", () => {
    document.querySelector("a").click();

    expect(locationHref).toHaveBeenCalledWith("mailto:fred@example.org");
  });
});
