# frozen_string_literal: true

# Adds the items in a customer's cart to one of their placed orders, instead of checking the cart
# out as a new order. The order keeps its number; its fees, taxes and payments are updated as when
# the customer changes it from the order page. The cart is emptied afterwards.
#
# Stock is taken as soon as the items are added. Check the cart's stock first (see
# Orders::CheckStockService): if an item can't be added anyway, nothing is added and the cart is
# kept as it was.
module Orders
  class AddCartToOrderService
    class Response
      attr_reader :error

      def initialize(error: nil)
        @error = error
      end

      def success?
        error.nil?
      end

      def failure?
        !success?
      end
    end

    def initialize(cart:, order:)
      @cart = cart
      @order = order
    end

    def call
      error = reason_not_addable
      return Response.new(error:) if error

      # requires_new: the controller calls this inside its own transaction (while locking the cart).
      # Without a savepoint of our own, the Rollback below would be ignored and the items added
      # before the failing one would stay in the order.
      @order.with_lock(requires_new: true) do
        unless add_cart_items
          error = :insufficient_stock
          raise ActiveRecord::Rollback
        end

        OrderManagement::Order::Updater.new(@order).update_after_items_change
        @cart.empty!
      end
      return Response.new(error:) if error

      # The cart controller calls this inside its own transaction: enqueue once it's committed,
      # so the job sees the added items.
      ActiveRecord.after_all_transactions_commit { AmendBackorderJob.perform_later(@order) }
      Response.new
    end

    private

    def reason_not_addable
      return :empty_cart if @cart.line_items.empty?
      return :order_not_addable unless order_addable?

      :unavailable_items unless cart_items_available?
    end

    # The order must be the customer's own, from the same shop and order cycle as the cart.
    def order_addable?
      @cart.user.present? &&
        @order.user == @cart.user &&
        @order.distributor == @cart.distributor &&
        @order.order_cycle == @cart.order_cycle &&
        @order.addable?
    end

    # Like checkout, refuses items the shop no longer sells in the order cycle.
    def cart_items_available?
      OrderCycles::DistributedVariantsService.new(@cart.order_cycle, @cart.distributor)
        .distributes_order_variants?(@cart)
    end

    # Adding an item takes its stock. The caller checks stock first, so this only
    # fails if an item sells out in between; then we stop and nothing is added.
    def add_cart_items
      @cart.line_items.includes(:variant).all? do |cart_item|
        variant = cart_item.variant
        # Use the shop's price and stock for the variant, as the cart did.
        variant_scoper.scope(variant)

        line_item = @order.contents.add(variant, cart_item.quantity, @order.shipment)
        line_item.errors.empty?
      end
    end

    def variant_scoper
      @variant_scoper ||= OpenFoodNetwork::ScopeVariantToHub.new(@order.distributor)
    end
  end
end
