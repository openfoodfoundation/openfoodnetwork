# frozen_string_literal: true

RSpec.describe PaypalRest::Provider do
  subject(:provider) {
    described_class.new(client_id: 'id', client_secret: 'secret', server: 'sandbox')
  }

  let(:client) { instance_double(PaypalRest::Client) }

  before { allow(PaypalRest::Client).to receive(:new).and_return(client) }

  describe "#create_order" do
    it "delegates to the client" do
      expect(client).to receive(:create_order).with(:order_request, request_id: 'req-1')

      provider.create_order(:order_request, request_id: 'req-1')
    end
  end

  describe "#purchase" do
    let(:source) { Spree::PaypalRestCheckout.create!(paypal_order_id: 'ORDER-123') }
    let(:options) { { currency: 'AUD' } }
    let(:paypal_order) do
      PaypalRest::Result.new(success: true, amount: '10.00', currency_code: 'AUD')
    end

    before do
      allow(client).to receive(:order_amount).with('ORDER-123').and_return(paypal_order)
    end

    it "captures the order and stores the capture details" do
      result = PaypalRest::Result.new(
        success: true,
        capture_id: 'CAPTURE-1',
        payer_id: 'PAYER-1',
        status: 'COMPLETED'
      )
      expect(client).to receive(:capture_order)
        .with('ORDER-123', request_id: 'ofn-capture-ORDER-123')
        .and_return(result)

      response = provider.purchase(1000, source, options)

      expect(response).to be_success
      expect(response.authorization).to eq('CAPTURE-1')
      expect(source.reload).to have_attributes(
        capture_id: 'CAPTURE-1', payer_id: 'PAYER-1', status: 'COMPLETED'
      )
    end

    it "keeps the stored payer ID when the capture response omits it" do
      source.update!(payer_id: 'PAYER-SAVED')
      result = PaypalRest::Result.new(
        success: true, capture_id: 'CAPTURE-1', payer_id: nil, status: 'COMPLETED'
      )
      allow(client).to receive(:capture_order).and_return(result)

      response = provider.purchase(1000, source, options)

      expect(response).to be_success
      expect(source.reload).to have_attributes(
        capture_id: 'CAPTURE-1', payer_id: 'PAYER-SAVED', status: 'COMPLETED'
      )
    end

    it "fails when the PayPal order amount differs from the payment amount" do
      allow(paypal_order).to receive(:amount).and_return('12.00')

      expect(client).not_to receive(:capture_order)

      response = provider.purchase(1000, source, options)

      expect(response).not_to be_success
      expect(response.message).to eq(
        "The amount approved on PayPal doesn't match the order total. Please try again."
      )
    end

    it "fails when the PayPal order currency differs from the payment currency" do
      allow(paypal_order).to receive(:currency_code).and_return('USD')

      expect(client).not_to receive(:capture_order)

      expect(Rails.logger).to receive(:warn).with(
        "PaypalRest::Provider: PayPal order amount 10.00 USD does not match payment amount " \
        "10.00 AUD"
      )

      response = provider.purchase(1000, source, options)

      expect(response).not_to be_success
      expect(response.message).to eq(
        "The amount approved on PayPal doesn't match the order total. Please try again."
      )
    end

    it "fails when the order lookup fails" do
      allow(client).to receive(:order_amount).and_return(
        PaypalRest::Result.new(success: false, error_message: 'Order not found')
      )

      expect(client).not_to receive(:capture_order)

      response = provider.purchase(1000, source, options)

      expect(response.message).to eq('Order not found')
    end

    it "fails when the source has no PayPal order ID" do
      source.paypal_order_id = nil

      expect(client).not_to receive(:order_amount)
      expect(client).not_to receive(:capture_order)

      response = provider.purchase(1000, source, options)

      expect(response).not_to be_success
      expect(response.message).to eq(
        "We couldn't complete the PayPal payment. " \
        "Please try again or choose another payment method."
      )
    end

    it "returns the PayPal error when the capture fails" do
      result = PaypalRest::Result.new(success: false, error_message: 'Order expired')
      allow(client).to receive(:capture_order).and_return(result)

      response = provider.purchase(1000, source, options)

      expect(response).not_to be_success
      expect(response.message).to eq('Order expired')
    end
  end

  describe "unsupported operations" do
    %i[authorize capture credit void refund].each do |operation|
      it "returns a clean failure for ##{operation}" do
        response = provider.public_send(operation, 1000, 'CAPTURE-1', {})

        expect(response).not_to be_success
        expect(response.message).to eq("This action isn't available for PayPal payments.")
      end
    end
  end
end
