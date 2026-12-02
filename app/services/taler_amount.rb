# frozen_string_literal: true

class TalerAmount
  # Demo backend instances will use the KUDOS currency.
  DEMO_PREFIX = "https://backend.demo.taler.net/instances"

  def self.format(instance_url, payment)
    "#{currency(instance_url, payment)}:#{payment.amount}"
  end

  def self.currency(instance_url, payment)
    return "KUDOS" if instance_url.starts_with?(DEMO_PREFIX)

    payment.order.currency
  end

  attr_reader :currency, :value

  def initialize(taler_order)
    @taler_order = taler_order
    @currency, @value = taler_order.fetch("contract_terms")["amount"].split(":", 2)
  end

  # Taler amounts look like "KUDOS:5.5". Money is given in cents.
  def matches?(money, payment)
    payment_currency = self.class.currency(@taler_order.status_url, payment)
    currency == payment_currency && BigDecimal(value) * 100 == money
  end
end
