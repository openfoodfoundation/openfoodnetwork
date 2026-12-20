# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Orders and distributors reports", swagger_doc: "v1.yaml" do
  let(:distributor) { create(:distributor_enterprise) }
  let(:other_distributor) { create(:distributor_enterprise) }
  let(:coordinator) { create(:distributor_enterprise) }
  let(:order_cycle) { create(:simple_order_cycle, coordinator:) }
  let(:other_order_cycle) { create(:simple_order_cycle, coordinator:) }

  let!(:order) { completed_order(distributor, order_cycle) }
  let(:other_hub_order) { completed_order(other_distributor, order_cycle) }
  let(:other_cycle_order) { completed_order(distributor, other_order_cycle) }

  before do
    login_as distributor.owner
  end

  def completed_order(hub, cycle)
    create(
      :completed_order_with_totals,
      distributor: hub,
      order_cycle: cycle
    ).tap(&:finalize!)
  end

  def returned_values(field)
    json_response[:data].
      filter_map { |row| row[field].presence&.to_s }.
      uniq
  end

  context "orders_and_distributors" do
    include_examples "API report order filters", "orders_and_distributors", nil, :order_id, :id

    it "excludes orders from an unmanaged hub" do
      other_hub_order

      get "/api/v1/reports/orders_and_distributors",
          params: { order_cycle_id: order_cycle.id }

      expect(response).to have_http_status(:ok)
      expect(returned_values(:order_id)).to eq([order.id.to_s])
    end

    it "preserves customer detail masking for a supplier" do
      supplier = order.line_items.first.supplier

      create(
        :enterprise_relationship,
        parent: supplier,
        child: distributor,
        permissions_list: [:add_to_order_cycle]
      )

      distributor.update!(
        enable_producers_to_edit_orders: false,
        show_customer_names_to_suppliers: false,
        show_customer_contacts_to_suppliers: false
      )

      login_as supplier.owner

      get "/api/v1/reports/orders_and_distributors", params: {
        order_cycle_id: order_cycle.id,
        distributor_id: distributor.id
      }

      expect(response).to have_http_status(:ok)
      expect(returned_values(:order_id)).to eq([order.id.to_s])
      expect(json_response[:data]).to all(
        include(
          customer_name: "< Hidden >",
          customer_email: "< Hidden >",
          customer_phone: "",
          customer_city: ""
        )
      )
    end
  end
  it "filters orders using both completion-date bounds" do
    order.update_columns(completed_at: Time.zone.parse("2026-10-15 12:00:00"))
    other_cycle_order.update_columns(completed_at: Time.zone.parse("2026-10-10 12:00:00"))
    later_order = create(
      :completed_order_with_totals,
      distributor:,
      order_cycle:
    ).tap(&:finalize!)
    later_order.update_columns(completed_at: Time.zone.parse("2026-10-20 12:00:00"))

    get "/api/v1/reports/orders_and_distributors", params: {
      distributor_id: distributor.id,
      q: {
        completed_at_gt: "2026-10-14",
        completed_at_lt: "2026-10-16"
      }
    }

    expect(response).to have_http_status(:ok)
    expect(returned_values(:order_id)).to eq([order.id.to_s])
  end
end
