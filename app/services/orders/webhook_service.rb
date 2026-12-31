# frozen_string_literal: true

# Notify configured webhook endpoints when an order is placed while a balance is
# still due, so an integration can initiate an external payment flow (e.g. a
# local currency) without the Open Food Network natively supporting it.
# The payload is delivered asynchronously.

module Orders
  class WebhookService
    def self.create_balance_due_job(order:)
      return if order.order_cycle.nil?

      payment = FindPaymentService.new(order).last_pending_payment_excluding_credit

      # Without a payment method there is nothing for an integration to act on.
      return if payment&.payment_method.nil?

      payload = WebhookPayload.new(order:, payment:, enterprise: order.distributor).to_hash

      coordinator = order.order_cycle.coordinator
      endpoints = WebhookEndpointsService.for_coordinator(
        coordinator, webhook_type: "order_balance_due"
      )
      endpoints.each do |endpoint|
        WebhookDeliveryJob.perform_later(endpoint.url, "order.balance_due", payload,
                                         endpoint_id: endpoint.id)
      end
    end
  end
end
