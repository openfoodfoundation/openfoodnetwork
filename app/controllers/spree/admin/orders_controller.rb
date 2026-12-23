# frozen_string_literal: true

require 'open_food_network/spree_api_key_loader'

module Spree
  module Admin
    class OrdersController < Spree::Admin::BaseController
      include OpenFoodNetwork::SpreeApiKeyLoader

      helper CheckoutHelper

      before_action :load_order, only: [:edit, :update, :fire, :resend, :invoice, :print, :capture]
      before_action :refuse_changing_shipped_orders, only: [:update]
      before_action :load_distribution_choices, only: [:new, :create, :edit, :update]
      before_action :require_distributor_abn, only: :invoice
      before_action :restore_saved_query!, only: :index

      respond_to :html, :json

      def index
        orders = SearchOrders.new(search_params, spree_current_user).orders
        @pagy, @orders = pagy(orders, limit: params[:per_page] || 15)

        update_search_results if searching?
      end

      def new
        @order = Spree::Order.new
      end

      def edit
        @order.shipments.map(&:refresh_rates)
      end

      def create
        @order = Spree::Order.new(order_params.merge(created_by: spree_current_user))

        if @order.save(context: :require_distribution)
          redirect_to admin_order_customer_path(@order)
        else
          render :new
        end
      end

      def update
        on_update

        order_updated = order_params.present? && @order.update(order_params)

        unless order_updated && line_items_present?
          flash[:error] = @order.errors.full_messages.join(', ') if @order.errors.present?
          return redirect_to edit_admin_order_path(@order)
        end

        ::Orders::WorkflowService.new(@order).advance_to_payment

        if @order.complete?
          redirect_to edit_admin_order_path(@order)
        else
          # Jump to next step if order is not complete
          redirect_to admin_order_payments_path(@order)
        end
      end

      def bulk_management
        load_spree_api_key
      end

      def fire
        event = params[:e]
        @order.send_cancellation_email = params[:send_cancellation_email] != "false"
        @order.restock_items = params.fetch(:restock_items, "true") == "true"

        if allowed_events.include?(event) && @order.public_send(event.to_s)
          AmendBackorderJob.perform_later(@order) if @order.completed?
          flash[:success] = I18n.t("spree.order_updated")
        else
          flash[:error] = I18n.t("spree.cannot_perform_operation")
        end
      rescue Spree::Core::GatewayError => e
        flash[:error] = e.message.to_s
      ensure
        redirect_back_or_to(admin_dashboard_path)
      end

      def resend
        Spree::OrderMailer.confirm_email_for_customer(@order.id, true).deliver_later
        flash[:success] = t('admin.orders.order_email_resent')

        respond_with(@order) do |format|
          format.html { redirect_back_or_to(admin_dashboard_path) }
        end
      end

      def invoice
        Spree::OrderMailer.invoice_email(@order.id,
                                         current_user_id: spree_current_user.id ).deliver_later
        flash[:success] = t('admin.orders.invoice_email_sent')

        respond_with(@order) { |format|
          format.html { redirect_back_or_to edit_admin_order_path(@order) }
        }
      end

      def print
        if OpenFoodNetwork::FeatureToggle.enabled?(:invoices, spree_current_user)
          @order = if params[:invoice_id].present?
                     @order.invoices.find(params[:invoice_id]).presenter
                   else
                     ::Orders::GenerateInvoiceService.new(@order).generate_or_update_latest_invoice
                     @order.invoices.first.presenter
                   end
        end

        renderer = InvoiceRenderer.new
        send_data(
          renderer.render_to_string(@order, spree_current_user),
          filename: renderer.filename(@order),
          type: "application/pdf",
          disposition: "inline"
        )
      end

      def capture
        payment_capture = ::Orders::CaptureService.new(@order)

        if payment_capture.call
          render turbo_stream: turbo_stream.replace(
            "order_#{@order.id}",
            partial: "spree/admin/orders/table_row", locals: { order: @order.reload, success: true }
          )
        else
          flash.now[:error] = capture_failure_message(payment_capture)
          render_capture_flashes
        end
      rescue StandardError => e
        logger.error "#{e.class}: #{e.message}"
        Alert.raise(
          e,
          order: { number: @order.number }, context: { action: "capture" }
        )
        flash.now[:error] = t(:payment_processing_failed)
        render_capture_flashes unless performed?
      end

      def bulk_credit
        # Load selected orders
        orders = Permissions::Order.new(spree_current_user).editable_orders.where(
          id: params[:bulk_ids]
        )

        # credit orders
        streams = []
        orders.each do |order|
          credit_response = ::Orders::CustomerCreditService.new(order).refund(
            user: spree_current_user
          )

          if credit_response.failure?
            flash[:error] =
              t(".could_not_credit", order_number: order.number, message: credit_response.message)
            streams << turbo_stream.append(
              "flashes", partial: "admin/shared/flashes", locals: { flashes: flash }
            )
          else
            streams << turbo_stream.replace(
              "order_#{order.id}", partial: "spree/admin/orders/table_row", locals: { order: }
            )
          end
        end

        render turbo_stream: streams
      end

      def bulk_carry_over_balance
        orders = Permissions::Order.new(spree_current_user).editable_orders.where(
          id: params[:bulk_ids]
        )

        streams = orders.map do |order|
          carry_over_response = OrderLocker.lock_order_and_variants(order) do
            ::Orders::CustomerCreditService.new(order).carry_balance(user: spree_current_user)
          end

          if carry_over_response.failure?
            flash[:error] = t(".could_not_carry_over", order_number: order.number,
                                                       message: carry_over_response.message)
            turbo_stream.append("flashes", partial: "admin/shared/flashes",
                                           locals: { flashes: flash })
          else
            turbo_stream.replace("order_#{order.id}", partial: "spree/admin/orders/table_row",
                                                      locals: { order: })
          end
        end

        render turbo_stream: streams
      end

      def resend_confirmation_emails
        count = 0
        editable_orders.where(id: params[:bulk_ids]).find_each do |order|
          next unless can? :resend, order

          Spree::OrderMailer.confirm_email_for_customer(order.id, true).deliver_later
          count += 1
        end

        bulk_action_feedback("admin.resend_confirmation_emails_feedback", count)
      end

      def send_invoices
        count = 0
        editable_orders.invoiceable.where(id: params[:bulk_ids]).find_each do |order|
          next unless order.distributor.can_invoice?

          Spree::OrderMailer.invoice_email(order.id, current_user_id: spree_current_user.id).
            deliver_later
          count += 1
        end

        bulk_action_feedback("admin.send_invoice_feedback", count)
      end

      def bulk_cancel
        cancelled_orders = ::Orders::BulkCancelService.new(params, spree_current_user).call

        render turbo_stream: [
          turbo_stream.dispatch_event("body", "modal:close"),
          *cancelled_orders.map { |order|
            turbo_stream.replace(
              "order_#{order.id}", partial: "spree/admin/orders/table_row", locals: { order: }
            )
          }
        ]
      end

      private

      def capture_failure_message(payment_capture)
        return payment_capture.gateway_error if payment_capture.gateway_error
        return t("admin.orders.#{payment_capture.error}") if payment_capture.error.present?

        t(:payment_processing_failed)
      end

      def render_capture_flashes
        render turbo_stream: turbo_stream.append(
          "flashes", partial: "admin/shared/flashes", locals: { flashes: flash }
        )
      end

      def editable_orders
        Permissions::Order.new(spree_current_user).editable_orders
      end

      def bulk_action_feedback(i18n_key, count)
        flash.now[:success] = t(i18n_key, count:)
        render turbo_stream: [
          turbo_stream.dispatch_event("body", "modal:close"),
          turbo_stream.append(
            "flashes", partial: "admin/shared/flashes", locals: { flashes: flash }
          )
        ]
      end

      def line_items_present?
        return true if @order.line_items.any?

        @order.errors.add(:line_items, I18n.t("spree.errors.messages.blank"))
        false
      end

      def update_search_results
        session[:admin_orders_search] = search_params

        render cable_ready: cable_car.inner_html(
          "#orders-index",
          partial("spree/admin/orders/table", locals: { pagy: @pagy, orders: @orders })
        )
      end

      def searching?
        params[:q].present? && request.format.symbol == :cable_ready
      end

      def search_params
        default_filters.deep_merge(
          params.permit(:page, :per_page, :shipping_method_id, q: {})
        ).to_h.with_indifferent_access
      end

      def default_filters
        { q: { completed_at_not_null: 1, s: "completed_at desc" } }
      end

      def restore_saved_query!
        return unless request.format.html?

        @_params = ActionController::Parameters.new(session[:admin_orders_search] || {})
        @stored_query = search_params.to_query
      end

      def on_update
        @order.recreate_all_fees!

        return if @order.cart?

        @order.create_tax_charge!
        @order.update_order!
      end

      def refuse_changing_shipped_orders
        return unless @order.shipped?

        flash[:error] = I18n.t("spree.admin.orders.add_product.cannot_add_item_to_shipped_order")
        redirect_to edit_admin_order_path(@order)
      end

      def order_params
        return params[:order] if params[:order].blank?

        params.require(:order).permit(:distributor_id, :order_cycle_id)
      end

      def load_order
        if params[:id]
          @order = Order.includes(:adjustments, :shipments, line_items: :adjustments).
            find_by!(number: params[:id])
        end
        authorize! action, @order
      end

      def model_class
        Spree::Order
      end

      def require_distributor_abn
        return if @order.distributor.can_invoice?

        flash[:error] = t(:must_have_valid_business_number,
                          enterprise_name: @order.distributor.name)
        respond_with(@order) { |format|
          format.html { redirect_to edit_admin_order_path(@order) }
        }
      end

      def load_distribution_choices
        @shops = Enterprise.is_distributor.managed_by(spree_current_user).by_name

        ocs = OrderCycle.includes(:suppliers, :distributors).managed_by(spree_current_user)
        @order_cycles = ocs.soonest_closing +
                        ocs.soonest_opening +
                        ocs.closed +
                        ocs.undated
      end

      def allowed_events
        %w{cancel resume}
      end
    end
  end
end
