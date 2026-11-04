# frozen_string_literal: true

require 'system_helper'

RSpec.describe "Admin -> Order -> Payments" do
  include AuthenticationHelper
  include TableHelper

  let(:distributor) { build(:distributor_enterprise) }
  let(:order) { create(:completed_order_with_fees, distributor:, payments: [payment]) } # total: $26
  let(:payment) {
    build(:payment, :completed, payment_method: taler, source: taler, response_code: "taler-id-1",
                                amount: 45.75) # overpaid $19.75
  }
  let(:taler) {
    Spree::PaymentMethod::Taler.new(
      name: "Taler",
      distributors: [distributor],
      environment: "test",
      preferred_instance_url: "https://taler.example.com",
      preferred_password: "sandbox",
    )
  }

  before do
    login_as distributor.owner
  end

  it "allows to void a Taler payment" do
    order_status = {
      order_status: "paid",
      contract_terms: {
        amount: "KUDOS:2",
      }
    }
    token_endpoint = "https://taler.example.com/private/token"
    order_endpoint = "https://taler.example.com/private/orders/taler-id-1"
    refund_endpoint = "https://taler.example.com/private/orders/taler-id-1/refund"
    stub_request(:post, token_endpoint).to_return(body: { token: "abc" }.to_json)
    stub_request(:get, order_endpoint).to_return(body: order_status.to_json)
    stub_request(:post, refund_endpoint).to_return(body: "{}")

    visit admin_order_payments_path(order.number)

    within row_containing("Taler") do
      expect(page).to have_text "COMPLETED"
      expect(page).to have_link "Void"

      click_link class: "icon-void"
    end

    # Wait for the full page load before looking inside the new row.
    expect(page).to have_text "VOID"
    within row_containing("Taler") do
      expect(page).not_to have_link "Void"
    end
  end

  it "allows to credit a Taler payment" do
    order_status = {
      order_status: "paid",
      contract_terms: {
        amount: "KUDOS:2",
      }
    }
    token_endpoint = "https://taler.example.com/private/token"
    order_endpoint = "https://taler.example.com/private/orders/taler-id-1"
    refund_endpoint = "https://taler.example.com/private/orders/taler-id-1/refund"
    stub_request(:post, token_endpoint).to_return(body: { token: "abc" }.to_json)
    stub_request(:get, order_endpoint).to_return(body: order_status.to_json)
    stub_request(:post, refund_endpoint).to_return(body: "{}")

    visit admin_order_payments_path(order.number)

    expect(page).to have_content "CREDIT OWED : $-19.75"

    within row_containing("Taler") do
      expect(page).to have_text "$45.75"
      expect(page).to have_text "COMPLETED"
      expect(page).to have_link "Credit"

      click_link class: "icon-credit"
    end

    # Wait for the full page load before looking inside the new rows.
    expect(page).not_to have_content "CREDIT OWED"
    within row_containing("$45.75") do
      expect(page).to have_text "COMPLETED"
      expect(page).not_to have_link "Credit"
    end

    # Our payment system creates a new payment to show the credit.
    within row_containing("$-19.75") do
      expect(page).to have_text "COMPLETED"
      expect(page).not_to have_link "Void"
    end
  end
end
