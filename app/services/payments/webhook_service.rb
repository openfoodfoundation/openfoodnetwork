# frozen_string_literal: true

# Create a webhook payload for a payment status event.
# The payload will be delivered asynchronously.

module Payments
  class WebhookService
    def self.create_webhook_job(payment:, event:, at:)
      order = payment.order
      payload = WebhookPayload.new(payment:, order:, enterprise: order.distributor).to_hash

      coordinator = payment.order.order_cycle.coordinator
      endpoints_by_url = WebhookUrlsService.for_coordinator(
        coordinator, webhook_type: "payment_status_changed"
      )
      endpoints_by_url.each do |url, endpoint_ids|
        WebhookDeliveryJob.perform_later(url, event, payload, at:, endpoint_ids:)
      end
    end
  end
end
