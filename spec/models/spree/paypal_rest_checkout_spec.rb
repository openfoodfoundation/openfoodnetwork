# frozen_string_literal: true

RSpec.describe Spree::PaypalRestCheckout do
  it "stores the PayPal order, capture and payer identifiers" do
    source = described_class.create!(
      paypal_order_id: 'ORDER-1',
      capture_id: 'CAPTURE-1',
      payer_id: 'PAYER-1',
      status: 'COMPLETED'
    )

    expect(source.reload).to have_attributes(
      paypal_order_id: 'ORDER-1',
      capture_id: 'CAPTURE-1',
      payer_id: 'PAYER-1',
      status: 'COMPLETED'
    )
  end

  it "requires a PayPal order ID" do
    expect { described_class.create!(paypal_order_id: nil) }.to raise_error(ActiveRecord::NotNullViolation)
  end
end
