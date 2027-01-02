# frozen_string_literal: true

module PaypalRest
  Result = Struct.new(
    :success, :order_id, :approval_url, :capture_id, :payer_id,
    :status, :error_message, :amount, :currency_code,
    keyword_init: true
  ) do
    alias_method :success?, :success

    def failure?
      !success?
    end

    delegate :to_s, to: :error_message
  end
end
