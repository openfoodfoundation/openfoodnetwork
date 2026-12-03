angular.module('Darkswarm').factory 'CartState', ->
  # What the AngularJS parts of the shop need to know about the cart. The server-rendered
  # cart sidebar (CartSidebarComponent) is re-rendered on every cart change and is busy
  # while changes are being saved (cart-sidebar Stimulus controller).
  new class CartState
    empty: ->
      sidebar = document.getElementById("cart-sidebar")
      return true unless sidebar?

      busy = sidebar.getAttribute("aria-busy") == "true"
      !busy && !(parseInt(sidebar.dataset.itemCount, 10) > 0)
