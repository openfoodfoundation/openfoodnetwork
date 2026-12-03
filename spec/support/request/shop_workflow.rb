# frozen_string_literal: true

module ShopWorkflow
  # If a spec uses `within` but we want to check something outside of that
  # scope, we can search from the body element instead.
  def find_body
    page.all("body").first || page.find(:xpath, "ancestor::body")
  end

  def wait_for_cart
    within find_body do
      # The cart is busy from the first change until the update is saved.
      # The update may already be saved when we get here, so we don't insist
      # on seeing the busy state.
      # We ignore visibility in case the cart sidebar is not open.
      page.has_selector? '.cart-sidebar[aria-busy="true"]', visible: :all
      expect(page).not_to have_selector '.cart-sidebar[aria-busy="true"]', visible: :all
    end
  end

  def edit_cart
    wait_for_cart
    toggle_cart
    within '.cart-sidebar' do
      expect(page).to have_link 'Edit cart'
    end
    first("a.edit-cart").click
  end

  def have_price(price)
    have_selector ".variant-price", text: price
  end

  def add_enterprise_fee(enterprise_fee)
    order_cycle.exchanges.outgoing.first.enterprise_fees << enterprise_fee
  end

  def pick_order(order)
    allow_any_instance_of(ApplicationController).to receive(:session).and_return(
      order_id: order.id, access_token: order.token
    )
  end

  def add_product_to_cart(order, product, quantity: 1)
    CartService.new(order).update_variant(product.variants.first.id, quantity)

    # Recalculate fee totals
    order.recreate_all_fees!
  end

  # Add an item to the cart
  def click_add_to_cart(variant = nil, quantity = 1)
    within_variant(variant) do
      click_button "Add"
      (quantity - 1).times { click_button "Increase quantity" }
    end
    wait_for_cart
  end

  # Scoped by label rather than the material icon, because a group buy widget
  # has a second (max quantity) "+" button too.
  def click_increase_quantity(variant = nil)
    within_variant(variant) do
      click_button "Increase quantity"
    end
    wait_for_cart
  end

  def click_remove_from_cart(variant = nil, quantity = 1)
    within_variant(variant) do
      quantity.times { click_button "Decrease quantity" }
    end
    wait_for_cart
  end

  def fill_in_quantity(variant, quantity: 1)
    within_variant(variant) do
      input = find_field "Quantity"
      input.send_keys(:backspace)
      input.send_keys(quantity.to_s)
    end
    wait_for_cart
  end

  # Group buy: the max quantity stepper, next to the (min) quantity one above.
  def click_increase_max_quantity(variant, quantity: 1)
    within_variant(variant) do
      quantity.times { page.find("[data-action='add-to-cart#addMax']").click }
    end
    wait_for_cart
  end

  def click_decrease_max_quantity(variant, quantity: 1)
    within_variant(variant) do
      quantity.times { page.find("[data-action='add-to-cart#removeMax']").click }
    end
    wait_for_cart
  end

  def within_variant(variant = nil, &)
    selector = variant ? "#variant-#{variant.id}" : ".add-to-cart-component"
    expect(page).to have_selector selector
    within(selector, &)
  end

  # The row of a variant in the product list, around its add to cart widget
  def within_variant_row(variant, &)
    within(find("#variant-#{variant.id}").ancestor(".variants"), &)
  end

  def toggle_accordion(name)
    find("dd a", text: name).click
  end

  def add_variant_to_order_cycle(exchange, variant)
    ensure_supplier_exchange(exchange, variant.enterprise)
    exchange.variants << variant
  end

  def set_order_cycle(order, order_cycle)
    order.update_attribute(:order_cycle, order_cycle)
  end

  private

  # An order cycle needs an incoming exchange for a supplier
  # before having its products. Otherwise the data will be inconsistent and
  # and not all needed enterprises are loaded into the shop page.
  def ensure_supplier_exchange(exchange, supplier)
    oc = exchange.order_cycle
    return unless oc.exchanges.from_enterprise(supplier).incoming.empty?

    create(:exchange, order_cycle: oc, incoming: true,
                      sender: supplier, receiver: oc.coordinator)
  end
end
