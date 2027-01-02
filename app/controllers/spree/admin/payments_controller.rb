# frozen_string_literal: true

module Spree
  module Admin
    class PaymentsController < Spree::Admin::BaseController
      before_action :load_order
      before_action :load_payment, only: [:fire, :show]
      before_action :load_data, except: [:credit_customer, :pay_with_credit]
      before_action :can_transition_to_payment
      # We ensure that items are in stock before all screens if the order is in the Payment state.
      # This way, we don't allow someone to enter credit card details for an order only to be told
      # that it can't be processed.
      before_action :ensure_sufficient_stock_lines

      respond_to :html

      def index
        @payments = @order.payments
        return redirect_to new_admin_order_payment_url(@order) if @payments.empty?

        load_customer_credit
      end

      def new
        @payment = @order.payments.build
      end

      def create
        # Try to redeem VINE voucher first as we don't want to create a payment and complete
        # the order if it fails
        return redirect_to admin_order_payments_path(@order) unless redeem_vine_voucher

        @payment = @order.payments.build(object_params)
        load_payment_source
        begin
          unless @payment.save
            redirect_to admin_order_payments_path(@order)
            return
          end

          ::Orders::WorkflowService.new(@order).complete! unless @order.completed?

          authorize_stripe_sca_payment
          @payment.process_offline!
          flash[:success] = flash_message_for(@payment, :successfully_created)
          redirect_to admin_order_payments_path(@order)
        rescue Spree::Core::GatewayError => e
          flash[:error] = e.message.to_s
          redirect_to admin_order_payments_path(@order)
        end
      end

      # When a user fires an event, take them back to where they came from
      # (we can't use respond_override because Spree no longer uses respond_with)
      def fire
        event = params[:e]
        return unless event

        # capture_and_complete_order will complete the order, so we want to try to redeem VINE
        # voucher first and exit if it fails
        return if event == "capture_and_complete_order" && !redeem_vine_voucher

        # Because we have a transition method also called void, we do this to avoid conflicts.
        event = "void_transaction" if event == "void"
        if allowed_events.include?(event) && @payment.public_send("#{event}!")
          flash[:success] = t(:payment_updated)
        else
          flash[:error] = t(:cannot_perform_operation)
        end
      rescue StandardError => e
        logger.error e.message
        Alert.raise(e)
        flash[:error] = e.message
      ensure
        redirect_to request.referer
      end

      def credit_customer
        response = ::Orders::CustomerCreditService.new(@order).refund

        if response.success?
          flash[:success] = I18n.t("spree.admin.payments.customer_credit_successful")
        else
          flash[:error] = response.message
        end

        redirect_to admin_order_payments_path(@order)
      end

      def pay_with_credit
        response = nil
        # Locking the order stops other requests from adding a payment to it in the meantime.
        # It also makes it all or nothing: if the remaining payment fails, the credit payment is
        # rolled back too.
        OrderLocker.lock_order_and_variants(@order) do
          # Pending payments are voided when paying with credit, we reuse their payment method
          # for the remaining amount
          payment_method = ::Orders::FindPaymentService.new(@order)
            .last_pending_payment_excluding_credit&.payment_method
          response = customer_credit_service.pay_order(user: spree_current_user)
          add_remaining_payment(payment_method) if response.success?
        end

        if response.success?
          flash[:success] = response.message
        else
          flash[:error] = response.message
        end

        redirect_to admin_order_payments_path(@order)
      rescue StandardError => e
        Alert.raise(e)
        flash[:error] = t(".remaining_payment_failed")
        redirect_to admin_order_payments_path(@order)
      end

      private

      def customer_credit_service
        @customer_credit_service ||= ::Orders::CustomerCreditService.new(@order)
      end

      def load_customer_credit
        @available_credit = @order.customer&.credit_balance
        @can_pay_with_credit = customer_credit_service.can_pay?
        return unless customer_credit_service.cannot_pay_reason == :pending_gateway_payment

        @pay_with_credit_hint = customer_credit_service.can_pay_message
      end

      def add_remaining_payment(payment_method)
        @order.reload
        return if payment_method.nil? || @order.outstanding_balance.zero?

        @order.payments.create!(
          payment_method:, amount: @order.outstanding_balance.amount, state: "checkout"
        )
        # The new payment may come with a fee: update_order! adds it to the order and sets the
        # payment amount to the new balance due
        @order.update_order!
      end

      def load_payment_source
        if @payment.payment_method.is_a?(Gateway::StripeSCA) &&
           params[:card].present? &&
           (params[:card] != 'new')
          @payment.source = CreditCard.find_by(id: params[:card])
        end
      end

      def object_params
        if params[:payment] &&
           params[:payment_source] &&
           source_params = params.delete(:payment_source)[params[:payment][:payment_method_id]]
          params[:payment][:source_attributes] = source_params
        end

        params.require(:payment).permit(
          :amount, :payment_method_id,
          source_attributes: ::PermittedAttributes::PaymentSource.attributes
        )
      end

      def load_data
        @amount = params[:amount] || load_order.total

        # Only show payments for the order's distributor
        @payment_methods = PaymentMethod.
          available(:back_end).
          for_distributor(@order.distributor)

        @payment_method = if @payment&.payment_method
                            @payment.payment_method
                          else
                            @payment_methods.first
                          end

        credit_card_ids = @order.payments.from_credit_card.pluck(:source_id).uniq
        @previous_cards = CreditCard.where(id: credit_card_ids).with_payment_profile
      end

      # At this point admin should have passed through Customer Details step
      # where order.next is called which leaves the order in payment step
      #
      # Orders in complete, canceled, resumed, awaiting_return or returned
      # state also allow access to this controller
      #
      # Otherwise redirect user to the page where the missing piece can be
      # provided, with a message explaining what to do:
      # - no customer email, or products but no shipping address (the order
      #   can't reach payment without one): Customer Details,
      # - no line items: Order Details, to add products,
      # - otherwise: Order Details, to update and recalculate fees.
      def can_transition_to_payment
        return if @order.confirmation? || @order.payment? ||
                  @order.complete? || @order.canceled? || @order.resumed? ||
                  @order.awaiting_return? || @order.returned?

        if @order.email.blank? || items_without_shipping_address?
          flash[:notice] = I18n.t("spree.fill_in_customer_info")
          redirect_to edit_admin_order_customer_url(@order)
        elsif @order.line_items.empty?
          flash[:notice] = I18n.t("spree.admin.payments.add_products_before_payment")
          redirect_to edit_admin_order_url(@order)
        else
          flash[:notice] = I18n.t(
            "spree.admin.payments.update_fees_before_payment",
            button: I18n.t(:update_and_recalculate_fees)
          )
          redirect_to edit_admin_order_url(@order)
        end
      end

      def items_without_shipping_address?
        @order.line_items.any? && @order.ship_address.blank?
      end

      def ensure_sufficient_stock_lines
        return if !@order.payment? || @order.insufficient_stock_lines.blank?

        flash[:error] = I18n.t("spree.orders.line_item.insufficient_stock",
                               on_hand: "0 #{out_of_stock_item_names}")
        redirect_to edit_admin_order_url(@order)
      end

      def out_of_stock_item_names
        @order.insufficient_stock_lines.map do |line_item|
          line_item.variant.name
        end.join(", ")
      end

      def load_order
        @order = Order.find_by!(number: params[:order_id])
        authorize! action, @order
        @order
      end

      def load_payment
        @payment = @order.payments.find(params[:id])
      end

      def authorize_stripe_sca_payment
        return unless @payment.payment_method.instance_of?(Spree::Gateway::StripeSCA)

        OrderManagement::Order::StripeScaPaymentAuthorize.
          new(@order, payment: @payment, off_session: true).call!

        raise Spree::Core::GatewayError, I18n.t('authorization_failure') if @order.errors.any?

        return unless @payment.requires_authorization?

        raise Spree::Core::GatewayError, I18n.t('action_required')
      end

      def allowed_events
        %w{capture void_transaction credit refund internal_void resend_authorization_email
           capture_and_complete_order}
      end

      def redeem_vine_voucher
        vine_voucher_redeemer = Vine::VoucherRedeemerService.new(order: @order)
        if vine_voucher_redeemer.redeem == false
          # rubocop:disable-next Rails/DeprecatedActiveModelErrorsMethods
          flash[:error] = if vine_voucher_redeemer.errors.keys.include?(:redeeming_failed)
                            vine_voucher_redeemer.errors[:redeeming_failed]
                          else
                            I18n.t('checkout.errors.voucher_redeeming_error')
                          end
          return false
        end

        true
      end
    end
  end
end
