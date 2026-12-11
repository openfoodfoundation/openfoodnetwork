# frozen_string_literal: true

RSpec.shared_examples "API report order filters" do |report_type, subtype, field, identifier|
  context "when both hubs are managed by the user" do
    before do
      EnterpriseRole.create!(
        user: distributor.owner,
        enterprise: other_distributor
      )
      other_hub_order
      other_cycle_order
    end

    let(:report_options) do
      subtype ? { report_subtype: subtype } : {}
    end

    it "filters by both IDs without excluding older orders when dates are omitted" do
      order.update_columns(completed_at: 2.months.ago)

      get "/api/v1/reports/#{report_type}", params: report_options.merge(
        order_cycle_id: order_cycle.id,
        distributor_id: distributor.id
      )

      expect(response).to have_http_status(:ok)
      expect(returned_values(field)).
        to eq([order.public_send(identifier).to_s])
    end

    it "filters by order cycle alone" do
      get "/api/v1/reports/#{report_type}", params: report_options.merge(
        order_cycle_id: order_cycle.id
      )

      expect(response).to have_http_status(:ok)
      expect(returned_values(field)).to match_array(
        [
          order.public_send(identifier).to_s,
          other_hub_order.public_send(identifier).to_s
        ]
      )
    end

    it "filters by distributor alone" do
      get "/api/v1/reports/#{report_type}", params: report_options.merge(
        distributor_id: distributor.id
      )

      expect(response).to have_http_status(:ok)
      expect(returned_values(field)).to match_array(
        [
          order.public_send(identifier).to_s,
          other_cycle_order.public_send(identifier).to_s
        ]
      )
    end
  end
end
