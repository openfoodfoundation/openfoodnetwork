# frozen_string_literal: true

module PaymentGateways
  class PaypalRestController < BaseController
    include OrderStockCheck
    include OrderCompletion

    before_action :load_checkout_order, only: [:create, :confirm]
    before_action :handle_insufficient_stock, only: [:create, :confirm]
    before_action -> { check_order_cycle_expiry(should_empty_order: false) }, only: [
      :create, :confirm
    ]

    def create
      return redirect_to order_failed_route if @any_out_of_stock == true
      return no_payment_found if pending_payment.nil?

      result = payment_method.provider.create_order(order_request, request_id: create_request_id)

      if result.success?
        pending_payment.update!(source: paypal_source(result.order_id))
        redirect_to result.approval_url, allow_other_host: true
      else
        fail_checkout(result.error_message)
      end
    rescue PaypalRest::MoneyBuilder::UnsupportedCurrencyError => e
      unsupported_currency(e)
    end

    def confirm
      return redirect_to order_failed_route if @any_out_of_stock == true

      # Only accept our own PayPal order ID (`token`), so other orders can't be replayed.
      source = pending_payment&.source
      unless source.is_a?(Spree::PaypalRestCheckout) &&
             params[:token].present? && source.paypal_order_id == params[:token]
        return no_payment_found
      end

      source.update!(payer_id: params[:PayerID]) if params[:PayerID].present?

      # The capture happens when Spree processes the payment and calls #purchase.
      process_payment_completion!
    end

    def cancel
      flash[:notice] = I18n.t('spree.paypal.flash.cancel')
      redirect_to main_app.checkout_path
    end

    private

    def order_request
      PaypalRest::OrderRequestBuilderService.new(
        order: @order,
        payment: pending_payment,
        payment_method: payment_method,
        return_url: return_url,
        cancel_url: cancel_url
      ).call
    end

    def return_url
      payment_gateways_confirm_paypal_rest_url(payment_method_id: payment_method.id)
    end

    def cancel_url
      payment_gateways_cancel_paypal_rest_url
    end

    def payment_method
      @payment_method ||= pending_payment&.payment_method ||
                          Spree::PaymentMethod.find(params.expect(:payment_method_id))
    end

    def create_request_id
      # Include the amount, or PayPal returns the old order after the cart changes.
      "ofn-create-#{@order.number}-#{pending_payment.id}-#{pending_payment.amount}"
    end

    def pending_payment
      @pending_payment ||= begin
        payments = @order.pending_payments.select do |payment|
          payment.payment_method.is_a?(Spree::Gateway::PayPalRest) &&
            (params[:payment_method_id].blank? ||
              payment.payment_method_id == params[:payment_method_id].to_i)
        end

        payments.max_by(&:created_at)
      end
    end

    def paypal_source(paypal_order_id)
      Spree::PaypalRestCheckout.create_or_find_by!(paypal_order_id:)
    end

    def no_payment_found
      flash[:error] = I18n.t('spree.paypal.flash.no_payment_found')
      redirect_to main_app.checkout_step_path(:payment)
    end

    # A known limitation, not a failure to alert on.
    def unsupported_currency(error)
      Rails.logger.warn("PaypalRestController#create: #{error.message}")
      flash[:error] = I18n.t(
        'spree.paypal.rest.errors.unsupported_currency', currency: @order.currency
      )
      redirect_to main_app.checkout_step_path(:payment)
    end

    def fail_checkout(message)
      Rails.logger.error("PaypalRestController#create: #{message}")
      Alert.raise_with_record(StandardError.new(message), @order)

      flash[:error] = I18n.t('spree.paypal.flash.generic_error', reasons: message)
      redirect_to main_app.checkout_step_path(:payment)
    end
  end
end
