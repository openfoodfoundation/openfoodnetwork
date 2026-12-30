angular.module('Darkswarm').factory 'Variants', ($rootScope, CurrentOrder) ->
  # Registers the variants of the product list with their cart quantities.
  #
  # The add to cart widgets (add-to-cart Stimulus controller) save changes to the cart
  # themselves and report the quantities they show with "cart:changed" events. Keeping
  # them here lets rows show the current quantities when they are rendered again.
  new class Variants
    constructor: ->
      @clear()
      for line_item in CurrentOrder.order?.line_items || []
        @line_items[line_item.variant.id] =
          quantity: line_item.quantity
          max_quantity: line_item.max_quantity
      window.addEventListener "cart:changed", @cartChanged

    # The cart is emptied when changing the order cycle.
    clear: ->
      @variants = {}
      @line_items = {}

    register: (variant)->
      @variants[variant.id] ||= @extend variant

    extend: (variant)->
      variant.label_name = @labelName(variant)
      variant.line_item = @lineItemFor(variant.id)
      variant

    # Same as SharedHelper#variant_label_name
    labelName: (variant) ->
      [variant.product_name, variant.display_name, variant.unit_to_display]
        .filter((part) -> part)
        .join(" - ")

    lineItemFor: (variantId) ->
      @line_items[variantId] ||= { quantity: 0, max_quantity: 0 }

    cartChanged: (event) =>
      { variantId, quantity, maxQuantity, onHand } = event.detail
      line_item = @lineItemFor(variantId)
      line_item.quantity = quantity
      line_item.max_quantity = maxQuantity if maxQuantity?

      variant = @variants[variantId]
      variant.on_hand = onHand if variant? && !variant.on_demand
      $rootScope.$applyAsync()
