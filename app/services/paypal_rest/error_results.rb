# frozen_string_literal: true

module PaypalRest
  # Builds failed results from PayPal responses, SDK exceptions and our own checks.
  module ErrorResults
    private

    def failure_from(response)
      message =
        if response.respond_to?(:errors) && response.errors.present?
          Array(response.errors).map { |error| error_description(error) }.join(" ")
        elsif response&.data.respond_to?(:message)
          response.data.message
        end

      failure(message)
    end

    def error_description(error)
      return error.description if error.respond_to?(:description) && error.description.present?

      error.to_s
    end

    def exception_failure(error)
      response = error.respond_to?(:response) ? error.response : nil
      raw_body = response.raw_body if response.respond_to?(:raw_body)
      paypal_message = parsed_error_details(raw_body)
      return failure(paypal_message) if paypal_message

      reason_phrase = response.reason_phrase if response.respond_to?(:reason_phrase)
      technical_failure(reason_phrase.presence || error.message)
    end

    # PayPal errors have a name, a message and details with an issue and a description.
    # https://developer.paypal.com/api/rest/responses/
    def parsed_error_details(raw_body)
      return nil if raw_body.blank?

      body = JSON.parse(raw_body)
      return nil unless body.is_a?(Hash)

      detail = Array(body['details']).first
      detail = {} unless detail.is_a?(Hash)
      detail['description'].presence || body['message'].presence
    rescue JSON::ParserError
      nil
    end

    # Messages from PayPal are meant for the payer, so we show them as they are.
    def failure(message)
      return technical_failure("PayPal request failed") if message.blank?

      Result.new(success: false, error_message: message)
    end

    # Our own diagnostics are logged and replaced with a translated message.
    def technical_failure(detail, message = I18n.t("spree.paypal.rest.errors.request_failed"))
      Rails.logger.warn("PaypalRest: #{detail}")
      Result.new(success: false, error_message: message)
    end
  end
end
