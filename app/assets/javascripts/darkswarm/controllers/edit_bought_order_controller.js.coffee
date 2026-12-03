angular.module('Darkswarm').controller "EditBoughtOrderController", ($scope, $resource, $timeout, CurrentOrder, Messages) ->
  $scope.showBought = false
  $scope.removeEnabled = true
  finalisedLineItems = CurrentOrder.order?.finalised_line_items || []

  isOnlyItemInOrder = (id) ->
    deletedItem = finalisedLineItems.find((item) -> item.id == id)
    finalisedLineItems.filter((item) -> item.order_id == deletedItem.order_id).length == 1

  $scope.deleteLineItem = (id) ->
    if isOnlyItemInOrder(id)
      Messages.error(t 'orders_cannot_remove_the_final_item')
      $scope.removeEnabled = false
      $timeout (->
        $scope.removeEnabled = true
      ), 10000
    else
      params = {id: id}
      success = (response) ->
        $(".line-item-" + id).remove()
        finalisedLineItems = finalisedLineItems.filter((item) -> item.id != id)
      fail = (error) ->
        console.log error

      $resource("/line_items/:id").delete(params, success, fail)
