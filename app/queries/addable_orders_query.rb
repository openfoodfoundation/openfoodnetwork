# frozen_string_literal: true

# The customer's placed orders that their cart can be added to, most recent first: orders in the
# cart's shop and order cycle that Spree::Order#addable? allows.
class AddableOrdersQuery
  def initialize(user:, cart:)
    @user = user
    @cart = cart
  end

  def call
    return [] if user.nil? || cart&.distributor.nil? || cart.order_cycle.nil?

    Spree::Order.complete
      .where(state: "complete", user:, distributor: cart.distributor,
             order_cycle: cart.order_cycle)
      .includes(:distributor, :order_cycle, :proxy_order)
      .order(completed_at: :desc)
      .select(&:addable?)
  end

  private

  attr_reader :user, :cart
end
