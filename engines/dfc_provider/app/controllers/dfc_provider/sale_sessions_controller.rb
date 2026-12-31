# frozen_string_literal: true

# The order cycles of a shop, as DFC SaleSessions.
#
# A DFC partner can read the products of an enterprise and the offer of a
# producer, but not the price that a buyer pays in an order cycle, which also
# depends on the distributor's price override and on the enterprise fees of the
# cycle. Each cycle in which this enterprise is the distributor is published as
# one sale session listing those offers. The list shows the open cycles; a
# session stays readable at its address after its cycle closes.
module DfcProvider
  class SaleSessionsController < DfcProvider::ApplicationController
    before_action :check_enterprise

    # A new endpoint, so it only speaks DFC v2: there is no older client to
    # keep compatible, and one format is less to maintain.
    before_action { @profile = "dfc-v2" }

    def index
      require_permission "ReadProducts"

      sessions = order_cycles.map { |order_cycle| build_session(order_cycle) }
      render_dfc(sessions, *related_subjects(sessions))
    end

    def show
      require_permission "ReadProducts"

      session = build_session(order_cycle)
      render_dfc(session, *related_subjects([session]))
    end

    private

    # Any cycle this enterprise distributes, open or not: the dates of the
    # session tell a client whether it accepts orders.
    def order_cycle
      @order_cycle ||= distributed_cycles.find(params.expect(:id))
    end

    # The cycles that are accepting orders right now.
    def order_cycles
      distributed_cycles.active
    end

    # Cycles reserved to some customers with tag rules are included: they are
    # the point of this endpoint, and we can't tell a DFC client who those
    # customers are, nor expose them.
    def distributed_cycles
      OrderCycle.with_distributor(current_enterprise).distinct.order(:id)
    end

    def build_session(order_cycle)
      SaleSessionBuilder.for_cycle(order_cycle, current_enterprise)
    end

    # The offered products are the same subjects as the catalog items, so a
    # client that already read the catalog can match them.
    def related_subjects(sessions)
      offers = sessions.flat_map(&:offers)
      [*offers, *offers.map(&:offeredItem).uniq(&:semanticId)]
    end
  end
end
