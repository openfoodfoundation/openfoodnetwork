# frozen_string_literal: true

# Create a webhook payload for a payment status event.
# The payload will be delivered asynchronously.

module Payments
  class WebhookService
    def self.create_webhook_job(payment:, event:, at:)
      order = payment.order
      payload = WebhookPayload.new(payment:, order:, enterprise: order.distributor).to_hash

      coordinator = payment.order.order_cycle.coordinator
      endpoints = WebhookEndpointsService.for_coordinator(
        coordinator, webhook_type: "payment_status_changed"
      )
      endpoints.each do |endpoint|
        WebhookDeliveryJob.perform_later(endpoint.url, event, payload,
                                         at:, endpoint_id: endpoint.id)
      end
    end
  end
end
