# frozen_string_literal: true

RSpec.describe AddableOrdersQuery do
  subject(:addable_orders) { described_class.new(user:, cart:).call }

  let(:user) { create(:user) }
  let(:distributor) { create(:distributor_enterprise, allow_order_additions: true) }
  let(:order_cycle) { create(:simple_order_cycle, distributors: [distributor]) }
  let(:cart) { create(:order, user:, distributor:, order_cycle:) }

  def place_order(completed_at:, distributor: self.distributor)
    create(:completed_order_with_totals, user:, distributor:, order_cycle:, completed_at:)
  end

  it "lists the customer's placed orders in the cart's shop and order cycle, most recent first" do
    older_order = place_order(completed_at: 2.days.ago)
    newer_order = place_order(completed_at: 1.day.ago)

    expect(addable_orders).to eq [newer_order, older_order]
  end

  it "leaves out orders from another shop" do
    other_shop = create(:distributor_enterprise, allow_order_additions: true)
    order = place_order(completed_at: 2.days.ago)
    place_order(completed_at: 1.day.ago, distributor: other_shop)

    expect(addable_orders).to eq [order]
  end

  it "leaves out subscription orders" do
    order = place_order(completed_at: 2.days.ago)
    subscription_order = place_order(completed_at: 1.day.ago)
    create(:proxy_order, order: subscription_order)

    expect(addable_orders).to eq [order]
  end

  it "is empty when the shop only allows other changes" do
    distributor.update!(allow_order_additions: false, allow_order_removals: true)
    place_order(completed_at: 1.day.ago)

    expect(addable_orders).to eq []
  end

  context "for a guest" do
    let(:user) { nil }
    let(:cart) { create(:order, user: nil, email: "guest@example.com", distributor:, order_cycle:) }

    it "is empty, even with another guest's order in the order cycle" do
      create(:completed_order_with_totals, user: nil, email: "other.guest@example.com",
                                           distributor:, order_cycle:)

      expect(addable_orders).to eq []
    end
  end
end
