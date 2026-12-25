# frozen_string_literal: true

RSpec.describe Spree::Admin::AdjustmentsController do
  let(:order) { create(:order, distributor:) }
  let(:distributor) { create(:distributor_enterprise, charges_sales_tax: true) }
  let(:tax_rate) { create(:tax_rate, amount: 0.1, included_in_price: true) }
  let(:tax_category) { tax_rate.tax_category }
  let(:params) {
    { adjustment: { label: "Discount", amount: "abc", tax_category_id: tax_category.id } }
  }

  before do
    allow(Spree::Config).to receive(:enable_localized_number?).and_return(localized)
    sign_in create(:admin_user)
  end

  shared_examples "rejecting an invalid amount" do |message|
    describe "POST /admin/orders/:order_number/adjustments" do
      it "shows an error and doesn't create an adjustment" do
        expect {
          post "/admin/orders/#{order.number}/adjustments", params:
        }.not_to change { Spree::Adjustment.count }

        expect(response.body).to include message
      end
    end

    describe "PUT /admin/orders/:order_number/adjustments/:id" do
      let!(:adjustment) {
        create(:adjustment, order:, adjustable: order, originator: nil, amount: 110, tax_category:)
      }

      before { Spree::TaxRate.adjust(order, [adjustment]) }

      it "shows an error and keeps the amount and its tax" do
        expect {
          put "/admin/orders/#{order.number}/adjustments/#{adjustment.id}", params:
        }.not_to change {
          adjustment.reload
          [adjustment.amount, adjustment.included_tax_total]
        }.from([110, 10])

        expect(response.body).to include message
      end
    end
  end

  context "with localized numbers enabled" do
    let(:localized) { true }

    it_behaves_like "rejecting an invalid amount",
                    "Amount has an invalid format. Please enter a number."
  end

  context "with localized numbers disabled" do
    let(:localized) { false }

    it_behaves_like "rejecting an invalid amount", "Amount is not a number"
  end
end
