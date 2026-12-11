# frozen_string_literal: true

module Api
  module V1
    class ReportParameters
      def initialize(report_type, report_subtype, params)
        @report_type = report_type
        @report_subtype = report_subtype
        @params = params
      end

      def to_h
        translated_params.merge(report_format: "json", report_subtype: @report_subtype)
      end

      private

      def translated_params
        case @report_type
        when "packing"
          packing_params
        when "customers", "products_and_inventory"
          top_level_params
        when "order_cycle_management"
          order_cycle_management_params
        when "xero_invoices"
          xero_params
        when "payments", "sales_tax"
          payment_params
        when "enterprise_fee_summary"
          enterprise_fee_params
        else
          order_params
        end
      end

      def top_level_params
        return top_level_ids.merge(q: query_filters) if @report_type == "customers"

        top_level_ids
      end

      def enterprise_fee_params
        @report_subtype == "fee_summary" ? fee_summary_params : order_params
      end

      def top_level_ids
        { order_cycle_id: @params[:order_cycle_id], distributor_id: @params[:distributor_id] }
      end

      def packing_params
        filters = {
          order_cycle_id_in: id_array(@params[:order_cycle_id]),
          order_distributor_id_in: id_array(@params[:distributor_id])
        }.compact
        filters.merge!(
          order_completed_at_gt: query_filters[:completed_at_gt].presence,
          order_completed_at_lt: query_filters[:completed_at_lt].presence
        )
        { q: filters }
      end

      def order_cycle_management_params
        filters = { distributor_id_in: id_array(@params[:distributor_id]) }.compact
        { order_cycle_id: @params[:order_cycle_id], q: filters.merge(date_filters) }
      end

      def xero_params
        filters = {
          order_cycle_id_eq: @params[:order_cycle_id].presence,
          distributor_id_eq: @params[:distributor_id].presence
        }.compact
        { q: filters.merge(date_filters) }
      end

      def payment_params
        filters = {
          order_cycle_id_in: id_array(@params[:order_cycle_id]),
          distributor_id_eq: @params[:distributor_id].presence
        }.compact
        { q: filters.merge(date_filters) }
      end

      def fee_summary_params
        filters = {
          order_cycle_ids: id_array(@params[:order_cycle_id]),
          distributor_ids: id_array(@params[:distributor_id])
        }.compact
        { q: filters.merge(date_filters) }
      end

      def order_params
        filters = {
          order_cycle_id_in: id_array(@params[:order_cycle_id]),
          distributor_id_in: id_array(@params[:distributor_id])
        }.compact
        { q: filters.merge(date_filters) }
      end

      def id_array(value)
        [value] if value.present?
      end

      def query_filters
        filters = @params[:q]
        filters.respond_to?(:to_h) ? filters.to_h.symbolize_keys : {}
      end

      # Explicit nil bounds prevent report defaults from adding a date window.
      def date_filters
        {
          completed_at_gt: query_filters[:completed_at_gt].presence,
          completed_at_lt: query_filters[:completed_at_lt].presence
        }
      end
    end
  end
end
