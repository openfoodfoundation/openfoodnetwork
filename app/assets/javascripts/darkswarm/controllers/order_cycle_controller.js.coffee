angular.module('Darkswarm').controller "OrderCycleCtrl", ($scope, $rootScope, $timeout, OrderCycle) ->
  $scope.order_cycle = OrderCycle.order_cycle
  $scope.OrderCycle = OrderCycle

angular.module('Darkswarm').controller "OrderCycleChangeCtrl", ($scope, $rootScope, $timeout, OrderCycle, Products, Variants, ChangeableOrdersAlert) ->
  # Track previous order cycle id for use with revertOrderCycle()
  $scope.previous_order_cycle_id = OrderCycle.order_cycle.order_cycle_id
  $scope.$watch 'order_cycle.order_cycle_id', (newValue, oldValue)->
    $scope.previous_order_cycle_id = oldValue

  $scope.changeOrderCycle = ->
    OrderCycle.push_order_cycle $scope.orderCycleChanged
    $timeout ->
      $("#order_cycle_id").trigger("closeTrigger")

  $scope.revertOrderCycle = ->
    $scope.order_cycle.order_cycle_id = $scope.previous_order_cycle_id

  $scope.orderCycleChanged = ->
    # push_order_cycle clears the cart server-side. Here we clear the cart quantities of
    # the product list. The cart sidebar reloads itself on the orderCycleSelected event.
    Variants.clear()
    Products.update()
    ChangeableOrdersAlert.reload()
    $rootScope.$broadcast 'orderCycleSelected'
    event = new CustomEvent('orderCycleSelected', detail: { orderCycleId: $scope.order_cycle.order_cycle_id })
    window.dispatchEvent(event)

  $scope.closesInLessThan3Months = () ->
    moment().diff(moment(OrderCycle.orders_close_at(),  "YYYY-MM-DD HH:mm:SS Z"), 'days') > -75
