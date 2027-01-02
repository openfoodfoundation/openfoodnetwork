# frozen_string_literal: true

RSpec.describe 'anonymize_data.rake' do
  describe ':anonymize' do
    it 'removes PayPal REST order, capture and payer identifiers' do
      highline = instance_double(HighLine, agree: true)
      allow(HighLine).to receive(:new).and_return(highline)

      source = Spree::PaypalRestCheckout.create!(
        paypal_order_id: 'ORDER-1', capture_id: 'CAPTURE-1', payer_id: 'PAYER-1',
        status: 'COMPLETED'
      )

      invoke_task "ofn:data:anonymize"

      expect(source.reload).to have_attributes(
        paypal_order_id: "ANONYMIZED-#{source.id}", capture_id: nil, payer_id: nil,
        status: 'COMPLETED'
      )
    end
  end
end
