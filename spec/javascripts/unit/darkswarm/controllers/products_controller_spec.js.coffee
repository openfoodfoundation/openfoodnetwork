describe 'ProductsCtrl', ->
  ctrl = null
  scope = null
  event = null
  Products = null
  Shopfront = null
  Taxons = null
  Properties = null
  currentHub = null

  beforeEach ->
    module('Darkswarm')
    Products =
      all: ->
      update: ->
      products: ["testy mctest"]
      loading: false
    OrderCycle =
      order_cycle: {}
    Taxons:
      taxons: []
    Properties: {}
    currentHub =
      id: 1
    Shopfront =
      shopfront:
        preferred_product_low_stock_display: true

    inject ($rootScope, $controller) ->
      scope = $rootScope
      ctrl = $controller 'ProductsCtrl', {$scope: scope, Products: Products, OrderCycle: OrderCycle, Shopfront: Shopfront, Taxons: Taxons, Properties: Properties, currentHub: currentHub}

  it "tells the add to cart widgets whether to display low stock", ->
    expect(scope.lowStockDisplay).toBe true

  it 'fetches products from Products', ->
    expect(scope.Products.products).toEqual ['testy mctest']

  it "blocks keypresses on code 13", ->
    event =
      keyCode: 13
      preventDefault: ->
    spyOn(event, 'preventDefault')
    scope.searchKeypress(event)
    expect(event.preventDefault).toHaveBeenCalled()
