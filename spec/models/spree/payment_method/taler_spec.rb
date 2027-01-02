# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Spree::PaymentMethod::Taler do
  subject(:taler) {
    Spree::PaymentMethod::Taler.new(
      preferred_instance_url: instance_url,
      preferred_password: "sandbox",
    )
  }
  let(:instance_url) { "https://backend.demo.taler.net/instances/sandbox" }
  let(:token_url) { "#{instance_url}/private/token" }

  describe "#external_payment_url" do
    it "creates an order reference and retrieves a URL to pay at", vcr: true do
      order = create(:order_ready_for_confirmation, payment_method: taler)

      url = subject.external_payment_url(order:)
      expect(url).to start_with "#{instance_url}/orders/"
      expect(url).to match "orders/20...[0-9A-Z-]{17}$"

      payment = order.payments.last.reload
      expect(payment.response_code).to match "20...[0-9A-Z-]{17}$"
    end

    it "creates the Taler order with the right currency" do
      order = create(:order_ready_for_confirmation, payment_method: taler)

      instance_url = "https://taler.example.com"
      token_url = "https://taler.example.com/private/token"
      order_url = "https://taler.example.com/private/orders"
      taler = Spree::PaymentMethod::Taler.new(
        preferred_instance_url: "https://taler.example.com",
        preferred_password: "sandbox",
      )

      stub_request(:post, token_url).to_return(body: { token: "1234" }.to_json)
      stub_request(:post, order_url)
        .with(body: /"amount":"AUD:10.0"/)
        .to_return(body: { order_id: "one" }.to_json)

      url = taler.external_payment_url(order:)
      expect(url).to eq "#{instance_url}/orders/one"
    end

    context "when the backend rejects the order" do
      let(:instance_url) { "https://taler.example.com" }
      let(:order_url) { "#{instance_url}/private/orders" }
      let(:order) { create(:order_ready_for_confirmation, payment_method: taler) }
      let(:error_message) {
        "The Taler payment backend could not create the order. " \
          "Please try again or contact the shop."
      }

      before do
        stub_request(:post, token_url).to_return(body: { token: "1234" }.to_json)
      end

      it "raises a GatewayError when the backend returns 401 Unauthorized" do
        stub_request(:post, order_url).to_return(
          status: 401,
          body: { code: 2015, hint: "Unauthorized", detail: "Check credentials" }.to_json,
        )
        expect(Alert).to receive(:raise).with(
          kind_of(Taler::RequestError),
          hash_including(taler: hash_including(
            instance_url:,
            response: hash_including("hint" => "Unauthorized"),
          )),
        )

        expect { taler.external_payment_url(order:) }.to raise_error(
          Spree::Core::GatewayError, error_message
        )
        expect(order.payments.last.reload.response_code).to be_nil
      end

      it "raises a GatewayError when the backend returns 404 Not Found" do
        stub_request(:post, order_url).to_return(
          status: 404,
          body: { code: 2000, hint: "instance unknown" }.to_json,
        )
        expect(Alert).to receive(:raise).with(
          kind_of(Taler::RequestError),
          hash_including(taler: hash_including(
            instance_url:,
            response: hash_including("hint" => "instance unknown"),
          )),
        )

        expect { taler.external_payment_url(order:) }.to raise_error(
          Spree::Core::GatewayError, error_message
        )
        expect(order.payments.last.reload.response_code).to be_nil
      end

      it "raises a GatewayError when the backend returns a non-JSON response" do
        stub_request(:post, order_url).to_return(status: 502, body: "<html>Bad Gateway</html>")
        expect(Alert).to receive(:raise).with(
          kind_of(Taler::RequestError),
          hash_including(taler: hash_including(
            instance_url:,
            response: "<html>Bad Gateway</html>",
          )),
        )

        expect { taler.external_payment_url(order:) }.to raise_error(
          Spree::Core::GatewayError, error_message
        )
        expect(order.payments.last.reload.response_code).to be_nil
      end

      it "raises a GatewayError when the connection times out" do
        stub_request(:post, order_url).to_timeout
        expect(Alert).to receive(:raise).with(
          kind_of(Taler::Error),
          hash_including(taler: hash_including(instance_url:)),
        )

        expect { taler.external_payment_url(order:) }.to raise_error(
          Spree::Core::GatewayError, error_message
        )
        expect(order.payments.last.reload.response_code).to be_nil
      end

      it "raises a GatewayError when the connection fails" do
        stub_request(:post, order_url).to_raise(SocketError)
        expect(Alert).to receive(:raise).with(
          kind_of(Taler::Error),
          hash_including(taler: hash_including(instance_url:)),
        )

        expect { taler.external_payment_url(order:) }.to raise_error(
          Spree::Core::GatewayError, error_message
        )
        expect(order.payments.last.reload.response_code).to be_nil
      end
    end
  end

  describe "#purchase" do
    let(:money) { 100 }
    let(:source) { taler }
    let(:payment) { build(:payment, amount: 1, response_code: "taler-order-7") }
    let(:order_url) { "#{instance_url}/private/orders/taler-order-7" }

    before do
      stub_request(:post, token_url).to_return(body: { token: "12345" }.to_json)
    end

    def stub_taler_order(order_status, amount = nil)
      body = { order_status: }
      body[:contract_terms] = { amount: } if amount

      stub_request(:get, order_url).to_return(body: body.to_json)
    end

    it "returns an ActiveMerchant response" do
      stub_taler_order("paid", "KUDOS:1")

      response = taler.purchase(100, nil, payment:)

      expect(response.success?).to eq true
      expect(response.message).to eq "paid"
    end

    it "translates error messages" do
      stub_taler_order("claimed")

      response = taler.purchase(nil, nil, payment:)

      expect(response.success?).to eq false
      expect(response.message).to eq "The payment request expired. Please try again."
    end

    it "fails when less than the payment amount was paid" do
      stub_taler_order("paid", "KUDOS:0.5")

      response = taler.purchase(money, source, payment:)

      expect(response.success?).to eq false
      expect(response.message).to eq(
        "The order changed after you started paying. " \
        "Please contact the shop about your payment and try again."
      )
    end

    it "fails when more than the payment amount was paid" do
      # We may want to change this scenario in the future.
      # Making an additional payment could be frustrating for the customer.
      # They may not have the funds either.
      # Recording the payment with a higher amount would enable a partial
      # refund in the admin interface. But since this is an edge-case that
      # has never happened to date, I'll keep it simple here.
      stub_taler_order("paid", "KUDOS:2")

      response = taler.purchase(money, source, payment:)

      expect(response.success?).to eq false
    end

    it "fails when paid in a different currency" do
      stub_taler_order("paid", "EUR:1")

      response = taler.purchase(money, source, payment:)

      expect(response.success?).to eq false
    end
  end

  describe "#credit" do
    let(:order_endpoint) { "#{instance_url}/private/orders/taler-order-8" }
    let(:refund_endpoint) { "#{order_endpoint}/refund" }
    let(:taler_refund_uri) {
      "taler://refund/backend.demo.taler.net/instances/sandbox/taler-order-8/"
    }

    before do
      stub_request(:post, token_url).to_return(body: { token: "12345" }.to_json)
    end

    it "starts the refund process" do
      order_status = {
        order_status: "paid",
        contract_terms: {
          amount: "KUDOS:2",
        },
        refund_amount: "KUDOS:0",
      }
      stub_request(:get, order_endpoint).to_return(body: order_status.to_json)
      stub_request(:post, refund_endpoint).to_return(body: { taler_refund_uri: }.to_json)

      order = create(:completed_order_with_totals)
      order.payments.create(
        amount: order.total, state: :completed,
        payment_method: taler,
        response_code: "taler-order-8",
      )
      expect {
        response = taler.credit(100, "taler-order-8", { payment: order.payments[0] })
        expect(response.success?).to eq true
      }.to enqueue_mail(PaymentMailer, :refund_available)
    end

    it "refunds cents" do
      order_status = {
        order_status: "paid",
        contract_terms: { amount: "KUDOS:10" },
        refund_amount: "KUDOS:0",
      }
      stub_request(:get, order_endpoint).to_return(body: order_status.to_json)
      stub_request(:post, refund_endpoint).to_return(body: { taler_refund_uri: }.to_json)

      payment = create(:payment, amount: 10, state: :completed, payment_method: taler)

      expect {
        taler.credit(340, "taler-order-8", { payment: })
      }.to enqueue_mail(PaymentMailer, :refund_available)
        .with("$3.40", payment, anything)
      expect(a_request(:post, refund_endpoint).with(body: hash_including(refund: "KUDOS:3.4")))
        .to have_been_made.once
    end

    it "adds to previous refunds" do
      order_status = {
        order_status: "paid",
        contract_terms: { amount: "KUDOS:10" },
        refund_amount: "KUDOS:3.4",
      }
      stub_request(:get, order_endpoint).to_return(body: order_status.to_json)
      stub_request(:post, refund_endpoint).to_return(body: { taler_refund_uri: }.to_json)

      payment = create(:payment, amount: 10, state: :completed, payment_method: taler)

      expect {
        taler.credit(200, "taler-order-8", { payment: })
      }.to enqueue_mail(PaymentMailer, :refund_available)
        .with("$2.00", payment, anything)
      expect(a_request(:post, refund_endpoint).with(body: hash_including(refund: "KUDOS:5.4")))
        .to have_been_made.once
    end

    it "raises an error if payment hasn't been taken yet" do
      order_status = { order_status: "claimed" }
      stub_request(:get, order_endpoint).to_return(body: order_status.to_json)

      order = create(:completed_order_with_totals)
      order.payments.create(
        amount: order.total, state: :completed,
        payment_method: taler,
        response_code: "taler-order-8",
      )
      expect {
        taler.credit(100, "taler-order-8", { payment: order.payments[0] })
      }.to raise_error StandardError, "Unsupported action"
    end
  end

  describe "#void" do
    let(:order_endpoint) { "#{instance_url}/private/orders/taler-order-8" }
    let(:refund_endpoint) { "#{order_endpoint}/refund" }
    let(:taler_refund_uri) {
      "taler://refund/backend.demo.taler.net/instances/sandbox/taler-order-8/"
    }

    before do
      stub_request(:post, token_url).to_return(body: { token: "12345" }.to_json)
    end

    it "starts the refund process" do
      order_status = {
        order_status: "paid",
        contract_terms: {
          amount: "KUDOS:2",
        }
      }
      stub_request(:get, order_endpoint).to_return(body: order_status.to_json)
      stub_request(:post, refund_endpoint).to_return(body: { taler_refund_uri: }.to_json)
      order = create(:completed_order_with_totals)
      order.payments.create(
        amount: order.total, state: :completed,
        payment_method: taler,
        response_code: "taler-order-8",
      )
      expect {
        response = taler.void("taler-order-8", { payment: order.payments[0] })
        expect(response.success?).to eq true
      }.to enqueue_mail(PaymentMailer, :refund_available)
    end

    it "returns early if payment already void" do
      order_status = {
        order_status: "claimed",
      }
      stub_request(:get, order_endpoint).to_return(body: order_status.to_json)
      order = create(:completed_order_with_totals)
      order.payments.create(
        amount: order.total, state: :completed,
        payment_method: taler,
        response_code: "taler-order-8",
      )
      expect {
        response = taler.void("taler-order-8", { payment: order.payments[0] })
        expect(response.success?).to eq true
      }.not_to enqueue_mail
    end
  end
end
