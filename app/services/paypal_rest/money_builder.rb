# frozen_string_literal: true

module PaypalRest
  module MoneyBuilder
    # PayPal rejects decimals in these currencies, but OFN totals can have cents.
    # https://developer.paypal.com/api/rest/reference/currency-codes/
    ZERO_DECIMAL_CURRENCIES = %w[HUF JPY TWD].freeze

    class UnsupportedCurrencyError < StandardError; end

    private

    def money(value, currency)
      if ZERO_DECIMAL_CURRENCIES.include?(currency)
        raise UnsupportedCurrencyError, "PayPal REST doesn't support #{currency} yet"
      end

      {
        currency_code: currency,
        value: format("%.2f", value)
      }
    end
  end
end
