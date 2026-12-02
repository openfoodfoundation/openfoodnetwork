# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "/payment_gateways/taler/:id" do
  let(:shop) { create(:distributor_enterprise) }
  let(:taler) {
    Spree::PaymentMethod::Taler.create!(
      name: "Taler",
      environment: "test",
      distributors: [shop],
      preferred_instance_url: "https://backend.demo.taler.net/instances/sandbox",
      preferred_password: "sandbox",
    )
  }
  let!(:order) { create(:order_ready_for_confirmation, payment_method: taler) }

  it "completes the order", :vcr do
    payment = Spree::Payment.last
    payment.update!(
      amount: 5.5,
      source: taler,
      payment_method: taler,
      # This is a Taler order id of a paid order on the test backend.
      # It may be gone when you try to re-record this test.
      # To create a new order, you need user interaction with a wallet.
      response_code: "2026.020-03R3ETNZZ0DVA",
      redirect_auth_url: "https://merchant.backend.where-we-paid.com",
    )

    get payment_gateways_confirm_taler_path(payment_id: payment.id)
    expect(response).to redirect_to(order_path(order, order_token: order.token))

    payment.reload
    expect(payment.state).to eq "completed"
  end

  it "redirects when payment invalid" do
    payment = Spree::Payment.last
    payment.update!(
      source: taler,
      payment_method: taler,
      state: "processing", # invalid state to start processing again
    )

    get payment_gateways_confirm_taler_path(payment_id: payment.id)
    expect(response).to redirect_to "/checkout/payment"

    payment.reload
    expect(payment.state).to eq "processing"

    order.reload
    expect(order.state).to eq "confirmation"
  end

  it "redirects when payment failed" do
    payment = Spree::Payment.last
    payment.update!(
      source: taler,
      payment_method: taler,
      response_code: "2026.020-03R3ETNZZ0DVA",
    )

    allow_any_instance_of(Taler::Order)
      .to receive(:fetch).with("order_status").and_return("claimed")

    get payment_gateways_confirm_taler_path(payment_id: payment.id)
    expect(response).to redirect_to "/checkout/payment"

    payment.reload
    expect(payment.state).to eq "failed"

    order.reload
    expect(order.state).to eq "confirmation"
  end

  context "when the customer changes the order while paying" do
    include_context "session helper"

    let(:instance_url) { "https://taler.example.com" }
    let!(:taler) {
      Spree::PaymentMethod::Taler.create!(
        name: "Taler",
        environment: "test",
        distributors: [shop],
        preferred_instance_url: instance_url,
        preferred_password: "secret",
      )
    }
    let!(:expensive_shipping) {
      create(:shipping_method_with, :flat_rate, amount: 1000, distributors: [shop])
    }
    let(:order) { create(:order_ready_for_payment, distributor: shop) }
    let(:taler_orders) { {} }

    before do
      stub_taler_backend(instance_url, taler_orders)
      sign_in order.user
      session_hash[:order_id] = order.id
    end

    # A fake merchant backend: it remembers the amount of each order it creates
    # and reports that amount as paid, like after the customer paid in the wallet.
    def stub_taler_backend(url, order_store = {})
      stub_request(:post, "#{url}/private/token")
        .to_return(body: { token: "12345" }.to_json)
      stub_request(:post, "#{url}/private/orders").to_return do |request|
        order_id = "taler-order-#{order_store.size + 1}"
        order_store[order_id] = JSON.parse(request.body).dig("order", "amount")
        { body: { order_id: }.to_json }
      end
      stub_request(:get, %r{#{url}/private/orders/}).to_return do |request|
        order_id = request.uri.path.split("/").last
        amount = order_store.fetch(order_id)
        { body: { order_status: "paid", contract_terms: { amount: } }.to_json }
      end
    end

    it "doesn't complete an expensive order paid with a small amount" do
      cheap_shipping = order.shipping_method

      # The customer opens the details step in two tabs.
      get checkout_step_path(:details)

      # The first tab chooses cheap shipping, Taler and clicks "Complete order".
      put checkout_update_path(step: "details", shipping_method_id: cheap_shipping.id)
      put checkout_update_path(
        step: "payment", order: { payments_attributes: [{ payment_method_id: taler.id }] }
      )
      expect(order.reload.state).to eq "confirmation"

      # Complete the order and get redirected to the Taler backend.
      put checkout_update_path(step: "summary")
      expect(response.body).to include "#{instance_url}/orders/taler-order-1"
      expect(taler_orders).to eq("taler-order-1" => "AUD:10.0")

      # The second tab submits the details step with expensive shipping.
      put checkout_update_path(step: "details", shipping_method_id: expensive_shipping.id)
      expect(order.reload.total).to eq 1010

      # The customer pays the Taler order in the wallet and returns to the shop.
      payment = order.payments.last
      get payment_gateways_confirm_taler_path(payment_id: payment.id)

      expect(response).to redirect_to "/checkout/payment"
      expect(payment.reload.state).to eq "failed"
      expect(order.reload.state).to eq "confirmation"
      expect(order.payment_total).to eq 0
    end
  end

  it "handles all variants going out of stock" do
    payment = Spree::Payment.last
    payment.update!(
      source: taler,
      payment_method: taler,
      response_code: "2026.020-03R3ETNZZ0DVA",
    )

    allow_any_instance_of(Taler::Order)
      .to receive(:fetch).with("order_status").and_return("paid")
    allow_any_instance_of(Taler::Order)
      .to receive(:fetch).with("contract_terms")
      .and_return({ "amount" => "KUDOS:10.0" })
    order.line_items[0].variant.on_hand = 0

    get payment_gateways_confirm_taler_path(payment_id: payment.id)
    expect(response).to redirect_to "/checkout/details"

    payment.reload
    expect(payment.state).to eq "completed"

    order.reload
    expect(order.state).to eq "confirmation"
  end
end
