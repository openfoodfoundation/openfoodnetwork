# frozen_string_literal: true

module PaypalRest
  module ResponseNormalizers
    include ErrorResults

    CAPTURE_ACCEPTED_STATUSES = [
      PaypalServerSdk::CaptureStatus::COMPLETED,
      PaypalServerSdk::CaptureStatus::PENDING,
    ].freeze

    private

    def normalize_order_amount(response)
      return failure_from(response) unless response&.success?

      purchase_unit = response.data&.purchase_units&.first
      amount = purchase_unit&.amount
      return technical_failure("PayPal did not return an order amount") if amount.nil?

      Result.new(
        success: true,
        amount: amount.value,
        currency_code: amount.currency_code
      )
    end

    def normalize_order(response)
      return failure_from(response) unless response&.success?

      order = response.data
      return technical_failure("PayPal did not return an order ID") if order&.id.blank?

      approval_link = approval_link_for(order)
      return technical_failure("PayPal did not return an approval URL") if approval_link.nil?

      Result.new(
        success: true,
        order_id: order.id,
        approval_url: approval_link.href,
        status: order.status
      )
    end

    def approval_link_for(order)
      Array(order.links).find do |link|
        %w[approve payer-action].include?(link.rel)
      end
    end

    def normalize_capture(response)
      return failure_from(response) unless response&.success?

      order = response.data
      capture = capture_from(order)

      # PENDING is accepted but not credited yet; complete the order like legacy PayPal.
      unless CAPTURE_ACCEPTED_STATUSES.include?(capture&.status)
        return technical_failure(
          "PayPal capture status: #{capture&.status || 'unknown'}",
          I18n.t("spree.paypal.rest.errors.capture_declined")
        )
      end

      return technical_failure("PayPal did not return a capture ID") if capture.id.blank?

      capture_result(order, capture)
    end

    def capture_from(order)
      purchase_unit = order.purchase_units&.first
      Array(purchase_unit&.payments&.captures).first
    end

    def capture_result(order, capture)
      Result.new(
        success: true,
        order_id: order.id,
        capture_id: capture.id,
        payer_id: order.payer&.payer_id,
        status: capture.status
      )
    end
  end
end
