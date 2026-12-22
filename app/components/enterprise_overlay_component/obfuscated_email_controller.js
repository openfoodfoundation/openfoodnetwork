import { Controller } from "stimulus";
import { locationHref } from "js/window_location_wrapper";

// Writes an email to an address that the page only has backwards, to keep it from bots
// looking for addresses. CSS shows it the right way round, see `span.email`.
export default class extends Controller {
  static values = { reversed: String };

  open(event) {
    event.preventDefault();

    locationHref(`mailto:${[...this.reversedValue].reverse().join("")}`);
  }
}
