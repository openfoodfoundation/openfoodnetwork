# frozen_string_literal: true

module Reporting
  module Reports
    module BulkCoop
      class PackingSheets < Base
        def query_result
          # The same account can order for several people, and the customer is missing if it
          # has been deleted. Neither should merge orders under the first person's name.
          table_items.group_by do |item|
            [item.order.customer || item.order, order_billing_address_name([item]), item.variant]
          end.values
        end

        def columns
          {
            customer: :order_billing_address_name,
            product: :product_name,
            variant: :full_name,
            sum_total: :total_quantity
          }
        end

        private

        def total_quantity(line_items)
          line_items.map(&:quantity).sum(&:to_i)
        end
      end
    end
  end
end
