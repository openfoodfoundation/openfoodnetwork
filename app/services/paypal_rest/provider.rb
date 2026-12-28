# frozen_string_literal: true

module PaypalRest
  class Provider
    def initialize(options = {})
      @client = Client.new(
        client_id: options[:client_id],
        client_secret: options[:client_secret],
        environment: options[:server]
      )
    end

    def create_order(order_request, request_id: nil)
      @client.create_order(order_request, request_id:)
    end

    def purchase(amount, source, options = {})
      return technical_failure("Missing PayPal order ID") if source&.paypal_order_id.blank?

      mismatch = amount_mismatch(source.paypal_order_id, amount, options[:currency])
      return mismatch if mismatch

      result = @client.capture_order(
        source.paypal_order_id, {}, request_id: "ofn-capture-#{source.paypal_order_id}"
      )

      capture_response(result, source)
    end

    def authorize(*)
      unsupported_operation(:authorize)
    end

    def capture(*)
      unsupported_operation(:capture)
    end

    def credit(*)
      unsupported_operation(:credit)
    end

    def void(*)
      unsupported_operation(:void)
    end

    def refund(*)
      unsupported_operation(:refund)
    end

    private

    def capture_response(result, source)
      return failed_response(result.error_message) unless result.success?

      source.update!(
        capture_id: result.capture_id,
        payer_id: result.payer_id.presence || source.payer_id,
        status: result.status
      )
      ActiveMerchant::Billing::Response.new(
        true, "PayPal capture #{result.status}", {}, authorization: result.capture_id
      )
    end

    def amount_mismatch(order_id, amount, currency)
      order = @client.order_amount(order_id)
      return failed_response(order.error_message) unless order.success?

      expected = BigDecimal(amount.to_s) / 100
      actual = BigDecimal(order.amount.to_s)
      return nil if actual == expected && order.currency_code == currency

      payment_amount = [format('%.2f', expected), currency].compact.join(" ")
      technical_failure(
        "PayPal order amount #{order.amount} #{order.currency_code} " \
        "does not match payment amount #{payment_amount}",
        I18n.t("spree.paypal.rest.errors.amount_mismatch")
      )
    end

    def failed_response(message)
      ActiveMerchant::Billing::Response.new(false, message)
    end

    def technical_failure(detail, message = I18n.t("spree.paypal.rest.errors.request_failed"))
      Rails.logger.warn("PaypalRest::Provider: #{detail}")
      failed_response(message)
    end

    def unsupported_operation(name)
      technical_failure(
        "#{name} is not supported for immediate-capture PayPal payments",
        I18n.t("spree.paypal.rest.errors.unsupported_operation")
      )
    end
  end
end
