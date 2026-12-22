angular.module('Darkswarm').factory "EnterpriseOverlay", ->
  # Opens the overlay about an enterprise, like the enterprise-overlay Stimulus controller.
  # See enterprise_overlay_container_controller.js.
  new class EnterpriseOverlay
    open: (enterprise)->
      return if enterprise.visible == 'hidden'
      url = "/enterprises/#{enterprise.id}/overlay"
      window.dispatchEvent(new CustomEvent("enterprise-overlay:open", detail: { url: url }))
