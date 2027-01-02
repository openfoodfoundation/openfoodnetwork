# frozen_string_literal: true

module PaypalRest
  class ItemsBuilderService
    include MoneyBuilder

    def initialize(order)
      @order = order
    end

    def call
      items = order.line_items.includes(variant: :product).map(&method(:line_item_data))

      positive_adjustments.each do |adjustment|
        items << adjustment_data(adjustment)
      end

      items.reject { |item| item[:unit_amount][:value].to_d.zero? }
    end

    def discount_total
      negative_adjustments_total = relevant_adjustments.
        select { |adjustment| adjustment.amount.negative? }.
        sum(&:amount)

      (-negative_adjustments_total + customer_credit).to_d
    end

    private

    attr_reader :order

    def relevant_adjustments
      # Tax and shipping have their own fields in PayPal's breakdown.
      @relevant_adjustments ||= begin
        separate = order.all_adjustments.tax.or(order.all_adjustments.shipping)
        order.all_adjustments.eligible.where.not(id: separate.select(:id)).to_a
      end
    end

    def positive_adjustments
      relevant_adjustments.select { |adjustment| adjustment.amount.positive? }
    end

    def customer_credit
      (Orders::FindPaymentService.new(order).last_customer_credit&.amount || 0).to_d
    end

    def line_item_data(item)
      {
        name: item.product.name.to_s.truncate(127),
        sku: item.variant.sku,
        quantity: item.quantity.to_s,
        unit_amount: money(item.price, order.currency),
        category: PaypalServerSdk::ItemCategory::PHYSICAL_GOODS
      }.compact
    end

    def adjustment_data(adjustment)
      {
        name: adjustment.label.to_s.truncate(127),
        quantity: "1",
        unit_amount: money(adjustment.amount, order.currency)
      }
    end
  end
end
