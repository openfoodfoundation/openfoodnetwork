angular.module('Darkswarm').directive "ofnChangeOrderCycle", (OrderCycle, CartState) ->
  # Compares chosen order cycle with pre-set OrderCycle. Will trigger
  # a confirmation if they are different, and Cart isn't empty
  restrict: "A"
  scope: true
  link: (scope, elm, attr)->
    order_cycle_id = ->
      parseInt elm.val()

    cart_needs_emptying = ->
      OrderCycle.order_cycle?.order_cycle_id && OrderCycle.order_cycle.order_cycle_id != order_cycle_id() && !CartState.empty()

    elm.bind 'change', (ev)->
      if cart_needs_emptying()
        if confirm t('confirm_oc_change')
          scope.changeOrderCycle()
        else
          scope.$apply ->
            scope.revertOrderCycle()
      else
        scope.changeOrderCycle()
