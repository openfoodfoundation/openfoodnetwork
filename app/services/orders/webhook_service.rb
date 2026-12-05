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
      endpoints_by_url = WebhookUrlsService.for_coordinator(
        coordinator, webhook_type: "order_balance_due"
      )
      endpoints_by_url.each do |url, endpoint_ids|
        WebhookDeliveryJob.perform_later(url, "order.balance_due", payload, endpoint_ids:)
      end
    end
  end
end
