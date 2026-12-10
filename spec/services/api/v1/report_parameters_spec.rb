# frozen_string_literal: true

require "spec_helper"

RSpec.describe Api::V1::ReportParameters do
  let(:params) do
    ActionController::Parameters.new(
      order_cycle_id: "12",
      distributor_id: "34",
      q: {
        completed_at_gt: "2026-10-01",
        completed_at_lt: "2026-11-01"
      }
    ).permit(:order_cycle_id, :distributor_id, q: [:completed_at_gt, :completed_at_lt])
  end

  let(:dates) do
    { completed_at_gt: "2026-10-01", completed_at_lt: "2026-11-01" }
  end

  it "translates packing parameters" do
    result = described_class.new("packing", "customer", params).to_h

    expect(result).to eq(
      report_format: "json", report_subtype: "customer",
      q: {
        order_cycle_id_in: ["12"], order_distributor_id_in: ["34"],
        order_completed_at_gt: "2026-10-01", order_completed_at_lt: "2026-11-01"
      }
    )
  end

  it "translates customers parameters" do
    result = described_class.new("customers", nil, params).to_h

    expect(result).to eq(
      report_format: "json", report_subtype: nil,
      order_cycle_id: "12", distributor_id: "34", q: dates
    )
  end

  it "translates products_and_inventory parameters" do
    result = described_class.new("products_and_inventory", "all_products", params).to_h

    expect(result).to eq(
      report_format: "json", report_subtype: "all_products",
      order_cycle_id: "12", distributor_id: "34"
    )
  end

  it "translates order_cycle_management parameters" do
    result = described_class.new("order_cycle_management", "payment_methods", params).to_h

    expect(result).to eq(
      report_format: "json", report_subtype: "payment_methods",
      order_cycle_id: "12", q: dates.merge(distributor_id_in: ["34"])
    )
  end

  it "translates xero_invoices parameters" do
    result = described_class.new("xero_invoices", "summary", params).to_h

    expect(result).to eq(
      report_format: "json", report_subtype: "summary",
      q: dates.merge(order_cycle_id_eq: "12", distributor_id_eq: "34")
    )
  end

  %w[payments sales_tax].each do |report_type|
    it "uses a scalar distributor filter for #{report_type}" do
      result = described_class.new(report_type, "example", params).to_h

      expect(result).to eq(
        report_format: "json",
        report_subtype: "example",
        q: dates.merge(order_cycle_id_in: ["12"], distributor_id_eq: "34")
      )
    end
  end

  it "uses plural array filters for enterprise fee summary" do
    result = described_class.new("enterprise_fee_summary", "fee_summary", params).to_h

    expect(result).to eq(
      report_format: "json",
      report_subtype: "fee_summary",
      q: dates.merge(order_cycle_ids: ["12"], distributor_ids: ["34"])
    )
  end

  %w[
    enterprise_fees_with_tax_report_by_order
    enterprise_fees_with_tax_report_by_producer
  ].each do |subtype|
    it "uses order filters for #{subtype}" do
      result = described_class.new("enterprise_fee_summary", subtype, params).to_h

      expect(result).to eq(
        report_format: "json",
        report_subtype: subtype,
        q: dates.merge(order_cycle_id_in: ["12"], distributor_id_in: ["34"])
      )
    end
  end

  %w[
    orders_and_distributors orders_and_fulfillment suppliers bulk_coop revenues_by_hub
  ].each do |report_type|
    it "uses order filters for #{report_type}" do
      result = described_class.new(report_type, nil, params).to_h

      expect(result).to eq(
        report_format: "json",
        report_subtype: nil,
        q: dates.merge(order_cycle_id_in: ["12"], distributor_id_in: ["34"])
      )
    end
  end

  it "omits absent ID filters" do
    result = described_class.new("packing", "customer", params.except(:order_cycle_id)).to_h

    expect(result[:q]).to eq(
      order_distributor_id_in: ["34"],
      order_completed_at_gt: "2026-10-01",
      order_completed_at_lt: "2026-11-01"
    )
  end

  it "omits blank scalar and array ID filters" do
    params[:order_cycle_id] = ""
    params[:distributor_id] = ""

    result = described_class.new("payments", "payment_totals", params).to_h

    expect(result[:q]).to eq(dates)
  end

  it "preserves explicit nil bounds when dates are omitted" do
    result = described_class.new("suppliers", nil, params.except(:q)).to_h

    expect(result[:q]).to eq(
      order_cycle_id_in: ["12"], distributor_id_in: ["34"],
      completed_at_gt: nil, completed_at_lt: nil
    )
  end

  it "translates an empty packing bound without discarding the supplied bound" do
    params[:q][:completed_at_gt] = ""

    result = described_class.new("packing", "customer", params).to_h

    expect(result[:q]).to eq(
      order_cycle_id_in: ["12"], order_distributor_id_in: ["34"],
      order_completed_at_gt: nil, order_completed_at_lt: "2026-11-01"
    )
  end
end
