# frozen_string_literal: true

require "system_helper"

RSpec.describe "Carrying an order's balance due over to the customer's next order" do
  include AuthenticationHelper

  let(:distributor) { create(:distributor_enterprise) }
  let!(:order) { create(:completed_order_with_fees, distributor:) }

  before do
    # Underpay by 0.57 to put the order payment state in "balance_due"
    payment = order.payments.first
    payment.complete!
    payment.update!(amount: order.total - 0.57)
    order.update_order!

    login_as distributor.owner
  end

  it "carries the balance over from the order's payments page" do
    visit admin_order_payments_path(order)

    click_on "Carry balance to next order"

    expect(page).to have_content "Balance carried over to next order"
    expect(page).not_to have_link "Carry balance to next order"

    # The carry-over can't be voided: the customer may already have paid it on a later order
    within "tr", text: "Customer credit" do
      expect(page).to have_content "0.57"
      expect(page).not_to have_css "a[data-action='internal_void']"
    end

    expect(order.reload.payment_state).to eq("paid")
    expect(order.customer.credit_balance).to eq(-0.57)
  end

  it "carries the balance over with the bulk action on the orders page" do
    visit admin_orders_path

    find("input[name='bulk_ids[]'][value='#{order.id}']").click
    find("span.icon-reorder", text: "Actions").click
    within ".ofn-drop-down .menu" do
      find("span", text: "Carry balance to next order").click
    end

    within "#order_#{order.id}" do
      expect(page).to have_css(".state.paid", text: /paid/i)
    end
    expect(order.customer.reload.credit_balance).to eq(-0.57)
  end

  context "when the order has a pending payment" do
    before { create(:payment, order:, amount: 0.57, state: "pending") }

    it "doesn't offer to carry the balance over" do
      visit admin_order_payments_path(order)

      expect(page).to have_content "Payments"
      expect(page).not_to have_link "Carry balance to next order"
    end
  end
end
