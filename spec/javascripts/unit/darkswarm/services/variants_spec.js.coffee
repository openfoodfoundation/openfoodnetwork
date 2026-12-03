describe 'Variants service', ->
  Variants = null
  variant = null
  $rootScope = null

  beforeEach ->
    variant =
      id: 1
      price: 80.5
      price_with_fees: 100
      on_hand: 5
    module 'Darkswarm'
    module ($provide) ->
      $provide.value "currentOrder",
        line_items: [{ variant: { id: 2 }, quantity: 3, max_quantity: 4 }]
      null
    inject ($injector)->
      Variants =  $injector.get("Variants")
      $rootScope = $injector.get("$rootScope")

  cartChanged = (detail) ->
    window.dispatchEvent(new CustomEvent("cart:changed", { detail }))

  it "will create a new variant", ->
    expect(Variants.register(variant)).toBe variant

  it "will return an existing variant rather than duplicating", ->
    Variants.register(variant)
    expect(Variants.register({id: 1})).toBe variant

  it "will return the same object as passed", ->
    expect(Variants.register(variant)).toBe variant

  describe "initialising the line_item", ->
    it "starts with an empty line item for variants not in the cart", ->
      expect(Variants.register(variant).line_item).toEqual { quantity: 0, max_quantity: 0 }

    it "takes the quantities of variants in the cart from the current order", ->
      expect(Variants.register({ id: 2 }).line_item).toEqual { quantity: 3, max_quantity: 4 }

  describe "when an add to cart widget reports a change", ->
    it "updates the quantities of the variant", ->
      Variants.register(variant)
      cartChanged { variantId: 1, quantity: 2, maxQuantity: 6, onHand: 5 }
      expect(variant.line_item).toEqual { quantity: 2, max_quantity: 6 }

    it "remembers the quantities of variants not registered yet", ->
      cartChanged { variantId: 1, quantity: 2, maxQuantity: null, onHand: 5 }
      expect(Variants.register(variant).line_item.quantity).toEqual 2

    it "updates the stock of the variant", ->
      Variants.register(variant)
      cartChanged { variantId: 1, quantity: 0, maxQuantity: null, onHand: 0 }
      expect(variant.on_hand).toEqual 0

    it "doesn't touch the stock of on demand variants", ->
      variant.on_demand = true
      Variants.register(variant)
      cartChanged { variantId: 1, quantity: 7, maxQuantity: null, onHand: Infinity }
      expect(variant.on_hand).toEqual 5

  it "clears registered variants and their quantities", ->
    Variants.register({ id: 2 })
    expect(Variants.variants[2]).toBeDefined()
    Variants.clear()
    expect(Variants.variants[2]).toBeUndefined()
    expect(Variants.register({ id: 2 }).line_item.quantity).toEqual 0

  describe "generating a label name", ->
    it "joins the product name, variant name and unit", ->
      variant =
        product_name: 'Apples'
        display_name: 'Pink Lady'
        unit_to_display: '1kg'
      expect(Variants.labelName(variant)).toEqual "Apples - Pink Lady - 1kg"

    it "leaves out a blank variant name", ->
      variant =
        product_name: 'Apples'
        display_name: ''
        unit_to_display: '1kg'
      expect(Variants.labelName(variant)).toEqual "Apples - 1kg"
