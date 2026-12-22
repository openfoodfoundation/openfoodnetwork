angular.module('Darkswarm').factory "EnterpriseListModal", ($modal, $rootScope, EnterpriseOverlay)->
  new class EnterpriseListModal
    open: (enterprises)->
      if Object.keys(enterprises).length > 1
        scope = $rootScope.$new(true)
        scope.enterprises = enterprises
        modalInstance = $modal.open(templateUrl: "enterprise_list_modal.html", scope: scope)
        # The overlay about the chosen enterprise takes the list's place.
        scope.openModal = (enterprise) ->
          modalInstance.close()
          EnterpriseOverlay.open enterprise
      else
        EnterpriseOverlay.open enterprises[Object.keys(enterprises)[0]]
