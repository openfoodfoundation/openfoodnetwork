# frozen_string_literal: true

require "system_helper"

RSpec.describe "As a consumer, I pay a balance carried over from a previous order" do
  include ShopWorkflow
  include CheckoutHelper
  include AuthenticationHelper

  let(:distributor) { create(:distributor_enterprise) }
  let(:user) { create(:user) }
  let(:customer) { create(:customer, enterprise: distributor, user:) }
  let!(:payment_method) {
    create(:payment_method, distributors: [distributor], name: "Pay at pickup")
  }
  let(:previous_order) { create(:completed_order_with_fees, distributor:, user:, customer:) }
  # Created once the balance has been carried over: it's added when the order reaches payment
  let(:order) { create(:order_ready_for_payment, distributor:, user:, customer:) }

  before do
    # Underpay by 0.57 to put the previous order in "balance_due"
    payment = previous_order.payments.first
    payment.complete!
    payment.update!(amount: previous_order.total - 0.57)
    previous_order.update_order!
  end

  it "settles the balance on completion, restores it on cancel and settles it again on resume" do
    # The hub carries the previous order's balance over to the customer's next order
    login_as distributor.owner
    visit admin_order_payments_path(previous_order)
    click_on "Carry balance to next order"

    expect(page).to have_content "Balance carried over to next order"
    expect(previous_order.reload.payment_state).to eq("paid")
    expect(customer.reload.credit_balance).to eq(-0.57)

    # The customer shops again at the same hub
    logout
    login_as user
    pick_order order
    visit checkout_step_path(:payment)

    expect(page).to have_content(
      "$0.57 balance due from order(s) #{previous_order.number} has been added to this order."
    )
    expect(page).to have_link previous_order.number

    choose "Pay at pickup"
    click_on "Next - Order summary"

    within ".summary-right" do
      expect(page).to have_selector "#order_total", text: with_currency(order.reload.total)
    end
    expect(order.total).to eq(order.item_total + order.ship_total + 0.57)

    place_order

    expect(order.reload.state).to eq("complete")
    expect(customer.reload.credit_balance).to eq(0.00)

    # The hub cancels the order: the customer owes the balance again
    logout
    allow_any_instance_of(ApplicationController).to receive(:session).and_call_original
    login_as distributor.owner
    visit edit_admin_order_path(order)

    find("#cancel_order_form").click
    within ".modal" do
      click_on "OK"
    end

    expect(page).to have_content "Cannot add item to canceled order"
    expect(order.reload.state).to eq("canceled")
    expect(customer.reload.credit_balance).to eq(-0.57)

    # The hub resumes the order: the balance is settled again
    accept_confirm do
      click_on "Resume"
    end

    expect(page).not_to have_content "Cannot add item to canceled order"
    expect(order.reload.state).to eq("resumed")
    expect(customer.reload.credit_balance).to eq(0.00)
  end
end
