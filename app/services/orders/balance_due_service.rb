# frozen_string_literal: true

module Orders
  # Adds a balance carried over from previous orders (a negative customer account balance) to the
  # customer's next order, clears the customer's account once that order is complete, and restores
  # the balance if the order is cancelled.
  # See Orders::CustomerCreditService#carry_balance for how a balance gets carried over.
  class BalanceDueService
    def initialize(order)
      @order = order
    end

    def apply
      return if customer.nil? || customer.guest?

      balance_due = -customer.credit_balance
      existing_adjustment = customer_adjustment
      if balance_due.positive?
        add_or_update_adjustment(existing_adjustment, balance_due)
      elsif existing_adjustment
        existing_adjustment.destroy
      else
        return
      end

      order.update_order!
    end

    # Called when the order completes, or is resumed after being cancelled.
    # `finalize!` only closes adjustments, so a finalized balance due adjustment means it's settled.
    def settle
      existing_adjustment = customer_adjustment
      return if existing_adjustment.nil? || existing_adjustment.finalized?

      # The order is already locked, so the customer lock needs its own transaction
      customer.with_lock(requires_new: true) do
        existing_adjustment.finalize!
        record_transaction(existing_adjustment.amount, paid_description)
      end
    end

    # Called when the order is cancelled: the customer owes the balance again
    def restore
      existing_adjustment = customer_adjustment
      return unless existing_adjustment&.finalized?

      customer.with_lock(requires_new: true) do
        existing_adjustment.unfinalize!
        record_transaction(-existing_adjustment.amount, restored_description)
      end
    end

    def customer_adjustment
      order.all_adjustments.balance_due.take
    end

    # The orders carried over since the customer's balance was last zero or in credit, oldest first
    def carried_over_orders
      customer.outstanding_carry_over_transactions
        .filter_map(&:payment).map(&:order).uniq.reverse
    end

    private

    attr_reader :order

    delegate :customer, to: :order

    def add_or_update_adjustment(existing_adjustment, balance_due)
      if existing_adjustment
        existing_adjustment.update_columns(amount: balance_due, label:)
      else
        # A closed adjustment keeps its amount: the order updater won't try to recalculate it.
        order.adjustments.create!(
          amount: balance_due, label:, originator: customer, order:, state: "closed"
        )
      end
    end

    def label
      t(:label, order_numbers: carried_over_orders.map(&:number).join(", "))
    end

    def paid_description
      t(:paid_description, order_number: order.number)
    end

    def restored_description
      t(:restored_description, order_number: order.number)
    end

    # Callers hold the customer lock
    def record_transaction(amount, description)
      customer.customer_account_transactions.create!(
        amount:, currency: CurrentConfig.get(:currency), description:
      )
    end

    def t(key, **)
      I18n.t(key, scope: "balance_due_service", **)
    end
  end
end
