# frozen_string_literal: true

RSpec.describe Reporting::Reports::BulkCoop::PackingSheets do
  subject(:report) { described_class.new(create(:admin_user), {}) }

  let(:distributor) { create(:distributor_enterprise) }
  let(:order_cycle) { create(:simple_order_cycle) }
  let(:variant) { create(:variant) }
  let(:rows) { report.rows.map { |row| [row.customer, row.sum_total] } }

  def place_order(user, firstname, quantity: 1)
    create(:order, user:, distributor:, order_cycle:, completed_at: 1.day.ago,
                   bill_address: create(:address, firstname:, lastname: "Pmo")).tap do |order|
      order.line_items << build(:line_item_with_shipment, variant:, quantity:)
    end
  end

  context "when orders for different people are placed from the same account" do
    let(:user) { create(:user) }
    let!(:customer) { create(:customer, user:, enterprise: distributor) }

    it "shows one row for each person" do
      orders = ["Client1", "Client2", "Client3"].map { |name| place_order(user, name) }

      expect(orders.map(&:customer)).to all eq customer
      expect(rows).to contain_exactly(
        ["Client1 Pmo", 1], ["Client2 Pmo", 1], ["Client3 Pmo", 1]
      )
    end

    it "adds up the orders of the same person" do
      place_order(user, "Client1", quantity: 1)
      place_order(user, "Client1", quantity: 2)

      expect(rows).to eq [["Client1 Pmo", 3]]
    end
  end

  context "when the customer records have been deleted" do
    it "doesn't merge the orders" do
      ["Client1", "Client2"].each do |firstname|
        user = create(:user)
        customer = create(:customer, user:, enterprise: distributor)
        place_order(user, firstname)
        customer.destroy!
      end

      expect(rows).to contain_exactly(["Client1 Pmo", 1], ["Client2 Pmo", 1])
    end
  end
end
