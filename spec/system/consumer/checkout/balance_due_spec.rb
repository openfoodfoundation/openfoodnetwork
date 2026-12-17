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
  let(:previous_order) { create(:completed_order_with_totals, distributor:, user:, customer:) }
  let(:order) { create(:order_ready_for_payment, distributor:, user:, customer:) }

  before do
    # What Orders::CustomerCreditService#carry_balance records for the previous order
    payment = create(:payment, order: previous_order, amount: 0.57, state: "completed",
                               payment_method: Spree::PaymentMethod.customer_credit)
    create(:customer_account_transaction, customer:, payment:, amount: -0.57,
                                          description: "Balance due carried over from order " \
                                                       "#{previous_order.number}")
  end

  it "settles the balance on completion, restores it on cancel and settles it again on resume" do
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
