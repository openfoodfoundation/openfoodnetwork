# frozen_string_literal: true

RSpec.describe Spree::Admin::AdjustmentsController do
  let(:order) { create(:completed_order_with_totals) }
  let(:tax_category) { create(:tax_category, name: "GST") }

  before { sign_in create(:admin_user) }

  describe "#create" do
    it "keeps the submitted values when the amount is invalid" do
      params = {
        adjustment: { amount: "abc", label: "Late fee", tax_category_id: tax_category.id }
      }

      expect {
        post("/admin/orders/#{order.number}/adjustments", params:)
      }.not_to change { order.adjustments.count }

      form = Capybara.string(response.body)
      expect(form).to have_field "adjustment[label]", with: "Late fee"
      expect(form).to have_select "adjustment[tax_category_id]", selected: "GST"
    end
  end
end
