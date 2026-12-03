import { Controller } from "stimulus";
import { renderStreamMessage } from "@hotwired/turbo";
import showHttpError from "js/services/show_http_error";

// Add to cart widget of the shopfront (AddToCartComponent, and its copy in
// the AngularJS product list: app/views/shop/products/_add_to_cart.html.haml).
//
// Quantity changes are saved to the cart with a debounce and only one
// request in flight at a time; changes made while saving are coalesced
// into a single follow-up request. The server responds with Turbo
// Streams re-rendering the cart sidebar (CartSidebarComponent).
//
// Group buy variants (groupBuyValue) show a second, labelled stepper for
// max_quantity instead of the "N in cart" / remaining stock elements, which
// group buy widgets don't render at all. Min and max are kept in the
// legacy invariant: min <= max <= stock on hand, and raising min above max
// pulls max up with it.
//
// Dispatches "cart:updating" and "cart:settled" events on window so the
// cart-sidebar controller can show the busy state while saving, and
// "cart:changed" with the quantities shown whenever they change (and on
// connect), so the AngularJS product list can keep its rows up to date.
//
// A variant can have more than one widget on a page, like a product page shown
// over the shop's product list. Widgets follow each other's changes
// (#sync), and the one changed saves it.
export default class extends Controller {
  static targets = [
    "addButton",
    "buttonContainer",
    "quantity",
    "plusButton",
    "nbItemInCart",
    "stock",
    "maxQuantityContainer",
    "maxQuantity",
    "maxPlusButton",
    "maxMinusButton",
  ];
  static values = {
    variantId: Number,
    variantOnHand: Number, // parses to the Infinity global when on demand
    lowStockDisplay: Boolean,
    groupBuy: Boolean,
    url: String,
    debounce: { type: Number, default: 1000 },
  };

  initialize() {
    this.saving = false;
    this.queued = false;
    this.dirty = false;
    this.savePending = false;
  }

  connect() {
    this.lastQuantity = this.quantity;
    if (this.groupBuyValue) this.lastMaxQuantity = this.maxQuantity;
    this.render();
    this.notifyChange();
  }

  // Saves a change waiting for the debounce: the widget may go away with the product page shown
  // over the list, or be replaced by a Turbo Stream.
  disconnect() {
    if (!this.savePending) return;

    clearTimeout(this.saveTimeout);
    this.save();
  }

  addEmpty() {
    this.updateQuantity(1);
  }

  add() {
    this.updateQuantity(this.quantity + 1);
  }

  remove() {
    this.updateQuantity(this.quantity - 1);
  }

  manual() {
    const value = parseInt(this.quantityTarget.value, 10);
    if (isNaN(value)) return; // wait until a number is entered

    this.updateQuantity(value);
  }

  addMax() {
    this.updateMaxQuantity(this.maxQuantity + 1);
  }

  removeMax() {
    this.updateMaxQuantity(this.maxQuantity - 1);
  }

  manualMax() {
    const value = parseInt(this.maxQuantityTarget.value, 10);
    if (isNaN(value)) return; // wait until a number is entered

    this.updateMaxQuantity(value);
  }

  // The cart has been emptied on the server, e.g. by changing the order cycle.
  clear() {
    this.show(0, 0);
    this.notifyChange();
  }

  // Another widget of the same variant changed: show its quantities. It saves them.
  // A change of this widget's own that isn't saved yet is left to save, as the latest.
  sync({ detail }) {
    if (this.notifying || detail.variantId !== this.variantIdValue || this.dirty) return;

    this.show(detail.quantity, detail.maxQuantity ?? this.maxQuantityOrZero);
  }

  // private

  get quantity() {
    return parseInt(this.quantityTarget.value, 10) || 0;
  }

  get maxQuantity() {
    return parseInt(this.maxQuantityTarget.value, 10) || 0;
  }

  get maxQuantityOrZero() {
    return this.groupBuyValue ? this.maxQuantity : 0;
  }

  // Shows quantities saved elsewhere, dropping a change of this widget's own that isn't saved.
  show(quantity, maxQuantity) {
    clearTimeout(this.saveTimeout);
    this.savePending = false;
    this.queued = false;

    this.quantityTarget.value = quantity;
    this.lastQuantity = quantity;
    if (this.groupBuyValue) {
      this.maxQuantityTarget.value = maxQuantity;
      this.lastMaxQuantity = maxQuantity;
    }
    this.render();

    if (this.dirty && !this.saving) this.setSettled();
  }

  updateQuantity(quantity) {
    const clamped = Math.max(0, Math.min(quantity, this.variantOnHandValue));
    this.quantityTarget.value = clamped;

    if (this.groupBuyValue) this.keepMaxAboveQuantity(clamped);

    if (clamped === this.lastQuantity) return;

    this.lastQuantity = clamped;
    this.render();
    this.notifyChange();
    this.scheduleSave();
  }

  // Group buy invariant: max is never below min. Raising min above max pulls max up with
  // it, and dropping min to 0 resets max too, so re-adding starts fresh at 1/1.
  keepMaxAboveQuantity(quantity) {
    if (quantity === 0) {
      this.maxQuantityTarget.value = 0;
      this.lastMaxQuantity = 0;
    } else if (this.maxQuantity < quantity) {
      this.maxQuantityTarget.value = quantity;
      this.lastMaxQuantity = quantity;
    }
  }

  updateMaxQuantity(quantity) {
    const clamped = Math.max(this.quantity, Math.min(quantity, this.variantOnHandValue));
    this.maxQuantityTarget.value = clamped;

    if (clamped === this.lastMaxQuantity) return;

    this.lastMaxQuantity = clamped;
    this.render();
    this.notifyChange();
    this.scheduleSave();
  }

  render() {
    const quantity = this.quantity;

    if (quantity > 0) {
      this.addButtonTarget.style.display = "none";
      this.buttonContainerTarget.style.display = "flex";
      if (this.groupBuyValue) this.maxQuantityContainerTarget.style.display = "flex";
    } else {
      this.addButtonTarget.style.display = "block";
      this.buttonContainerTarget.style.display = "none";
      if (this.groupBuyValue) this.maxQuantityContainerTarget.style.display = "none";
    }

    // disable buttons when we reach the stock on hand
    this.addButtonTarget.querySelector("button").disabled = this.variantOnHandValue < 1;
    this.plusButtonTarget.disabled = quantity >= this.variantOnHandValue;

    if (this.groupBuyValue) {
      const maxQuantity = this.maxQuantity;
      this.maxMinusButtonTarget.disabled = maxQuantity <= quantity;
      this.maxPlusButtonTarget.disabled = maxQuantity >= this.variantOnHandValue;
      return;
    }

    this.nbItemInCartTarget.textContent = I18n.t("js.shopfront.variant.quantity_in_cart", {
      quantity: quantity,
    });
    this.nbItemInCartTarget.style.visibility = quantity > 0 ? "visible" : "hidden";

    // display low stock if enabled and stock less than 3
    const showStock = quantity === 0 && this.lowStockDisplayValue && this.variantOnHandValue <= 3;
    this.stockTarget.style.display = showStock ? "block" : "none";
  }

  scheduleSave() {
    this.setDirty();
    clearTimeout(this.saveTimeout);
    this.savePending = true;
    this.saveTimeout = setTimeout(() => this.save(), this.debounceValue);
  }

  async save() {
    this.savePending = false;
    if (this.saving) {
      this.queued = true;
      return;
    }
    this.saving = true;

    try {
      const body = { quantity: this.quantity };
      if (this.groupBuyValue) body.max_quantity = this.maxQuantity;

      const response = await fetch(this.urlValue, {
        method: "PATCH",
        credentials: "same-origin",
        headers: {
          Accept: "text/vnd.turbo-stream.html",
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content,
        },
        body: JSON.stringify(body),
      });
      if (response.ok || response.status === 422) {
        // Validation errors (422) come as Turbo Streams with a flash message.
        renderStreamMessage(await response.text());
      } else {
        showHttpError(response.status);
      }
    } catch {
      // A network error; showHttpError alerts about it when passed no status.
      showHttpError();
    } finally {
      this.saving = false;
      if (this.queued) {
        this.queued = false;
        this.save();
      } else {
        this.setSettled();
      }
    }
  }

  notifyChange() {
    // Other widgets of the variant follow the change, this one doesn't need to.
    this.notifying = true;
    this.dispatch("changed", {
      target: window,
      prefix: "cart",
      detail: {
        variantId: this.variantIdValue,
        quantity: this.quantity,
        maxQuantity: this.groupBuyValue ? this.maxQuantity : null,
        onHand: this.variantOnHandValue,
      },
    });
    this.notifying = false;
  }

  setDirty() {
    if (this.dirty) return;

    this.dirty = true;
    this.dispatch("updating", {
      target: window,
      prefix: "cart",
      detail: { variantId: this.variantIdValue },
    });
  }

  setSettled() {
    this.dirty = false;
    // On window: a Turbo Stream may have replaced this widget in the meantime.
    this.dispatch("settled", {
      target: window,
      prefix: "cart",
      detail: { variantId: this.variantIdValue },
    });
  }
}
