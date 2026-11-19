# frozen_string_literal: true

RSpec.describe Spree::Admin::PaymentsController do
  let(:order) { create(:completed_order_with_fees) }
  let(:user) { create(:enterprise_user, enterprises: [order.distributor]) }

  before do
    sign_in user
  end

  describe "GET /admin/order/:order_number/payments/:id" do
    let(:payment) do
      create(
        :payment,
        order:,
        response_code: "pi_123",
        amount: order.total,
        state: "completed"
      )
    end

    before do
      order.update(payments: [])
      order.payments << payment
    end

    it "shows a payment" do
      get "/admin/orders/#{order.number}/payments/#{payment.id}"

      expect(response).to have_http_status(:ok)
    end

    context "with a payment that doesn't belong to the order" do
      let(:other_payment) do
        create(
          :payment,
          response_code: "pi_123",
          amount: 250.00,
          state: "completed"
        )
      end

      it "returns not found" do
        get "/admin/orders/#{order.number}/payments/#{other_payment.id}"

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "POST /admin/orders/:order_number/payments.json" do
    let(:params) do
      {
        payment: {
          payment_method_id: payment_method.id, amount: order.total
        }
      }
    end
    let(:payment_method) do
      create(:payment_method, distributors: [order.distributor])
    end

    it "creates a payment" do
      expect {
        post("/admin/orders/#{order.number}/payments.json", params:)
      }.to change { order.payments.count }.by(1)
    end

    it "redirect to payments page" do
      post("/admin/orders/#{order.number}/payments.json", params:)

      expect(response).to redirect_to(admin_order_payments_path(order))
      expect(flash[:success]).to eq "Payment has been successfully created!"
    end

    context "when failing to create payment" do
      it "redirects to payments page" do
        payment_mock = instance_double(Spree::Payment)
        allow(order.payments).to receive(:build).and_return(payment_mock)
        allow(payment_mock).to receive(:save).and_return(false)

        post("/admin/orders/#{order.number}/payments.json", params:)

        expect(response).to redirect_to(admin_order_payments_path(order))
      end
    end

    context "when a gateway error happens" do
      let(:payment_method) do
        create(:stripe_sca_payment_method, distributors: [order.distributor])
      end

      it "redirect to payments page" do
        allow(Spree::Order).to receive(:find_by!).and_return(order)

        stripe_sca_payment_authorize =
          instance_double(OrderManagement::Order::StripeScaPaymentAuthorize)
        allow(OrderManagement::Order::StripeScaPaymentAuthorize).to receive(:new)
          .and_return(stripe_sca_payment_authorize)
        # Simulate an error
        allow(stripe_sca_payment_authorize).to receive(:call!) do
          order.errors.add(:base, "authorization_failure")
        end

        post("/admin/orders/#{order.number}/payments.json", params:)

        expect(response).to redirect_to(admin_order_payments_path(order))
        expect(flash[:error]).to eq("Authorization Failure")
      end
    end

    context "with a VINE voucher", feature: :connected_apps do
      let(:vine_voucher) {
        create(:vine_voucher, code: 'some_code', enterprise: order.distributor, amount: 6)
      }
      let(:vine_voucher_redeemer) { instance_double(Vine::VoucherRedeemerService) }

      before do
        add_voucher_to_order(vine_voucher, order)

        allow(Vine::VoucherRedeemerService).to receive(:new).and_return(vine_voucher_redeemer)
      end

      it "completes the order and redirects to payment page" do
        expect(vine_voucher_redeemer).to receive(:redeem).and_return(true)

        post("/admin/orders/#{order.number}/payments.json", params:)

        expect(response).to redirect_to(admin_order_payments_path(order))
        expect(flash[:success]).to eq "Payment has been successfully created!"

        expect(order.reload.state).to eq "complete"
      end

      context "when redeeming the voucher fails" do
        it "redirect to payments page" do
          allow(vine_voucher_redeemer).to receive(:redeem).and_return(false)
          allow(vine_voucher_redeemer).to receive(:errors).and_return(
            { redeeming_failed: "Redeeming the voucher failed" }
          )

          post("/admin/orders/#{order.number}/payments.json", params:)

          expect(response).to redirect_to(admin_order_payments_path(order))
          expect(flash[:error]).to match "Redeeming the voucher failed"
        end
      end

      context "when an other error happens" do
        it "redirect to payments page" do
          allow(vine_voucher_redeemer).to receive(:redeem).and_return(false)
          allow(vine_voucher_redeemer).to receive(:errors).and_return(
            { vine_api: "There was an error communicating with the API" }
          )

          post("/admin/orders/#{order.number}/payments.json", params:)

          expect(response).to redirect_to(admin_order_payments_path(order))
          expect(flash[:error]).to match "There was an error while trying to redeem your voucher"
        end
      end
    end
  end

  describe "PUT /admin/orders/:order_number/payments/:id/fire" do
    let(:payment) do
      create(
        :payment,
        payment_method: stripe_payment_method,
        order:,
        response_code: "pi_123",
        amount: order.total,
        state: "completed"
      )
    end
    let(:stripe_payment_method) do
      create(:stripe_sca_payment_method, distributors: [order.distributor])
    end
    let(:headers) { { HTTP_REFERER: admin_order_payments_url(order) } }

    before do
      order.update(payments: [])
      order.payments << payment
    end

    context "with no event parameter" do
      it "redirect to payments page" do
        put(
          "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/fire",
          params: {},
          headers:
        )

        expect(response).to redirect_to(admin_order_payments_url(order))
      end
    end

    context "with no payment source" do
      it "redirect to payments page" do
        put(
          "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/fire?e=void",
          params: {},
          headers:
        )

        expect(response).to redirect_to(admin_order_payments_url(order))
      end
    end

    context "with a payment that doesn't belong to the order" do
      let(:other_payment) do
        create(
          :payment,
          payment_method: stripe_payment_method,
          response_code: "pi_123",
          amount: 250.00,
          state: "completed"
        )
      end

      it "returns not found" do
        put(
          "/admin/orders/#{order.number}/payments/#{other_payment.id}/fire?e=void",
          params: {},
          headers:
        )

        expect(response).to have_http_status(:not_found)
        expect(other_payment.reload.state).to eq("completed")
      end
    end

    context "with 'void' event" do
      before do
        return_mocked_payment(payment)
      end

      it "calls void_transaction! on payment" do
        expect(payment).to receive(:void_transaction!)

        put(
          "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/fire?e=void",
          params: {},
          headers:
        )
      end

      it "redirect to payments page" do
        allow(payment).to receive(:void_transaction!).and_return(true)

        put(
          "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/fire?e=void",
          params: {},
          headers:
        )

        expect(response).to redirect_to(admin_order_payments_url(order))
        expect(flash[:success]).to eq "Payment Updated"
      end

      context "when void_transaction! fails" do
        it "set an error flash message" do
          allow(payment).to receive(:void_transaction!).and_return(false)

          put(
            "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/fire?e=void",
            params: {},
            headers:
          )

          expect(response).to redirect_to(admin_order_payments_url(order))
          expect(flash[:error]).to eq "Could not update the payment"
        end
      end
    end

    context "with 'capture_and_complete_order' event" do
      before do
        return_mocked_payment(payment)
      end

      it "calls capture_and_complete_order! on payment" do
        expect(payment).to receive(:capture_and_complete_order!)

        put(
          "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/" \
          "fire?e=capture_and_complete_order",
          params: {},
          headers:
        )
      end

      it "redirect to payments page" do
        allow(payment).to receive(:capture_and_complete_order!).and_return(true)

        put(
          "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/" \
          "fire?e=capture_and_complete_order",
          params: {},
          headers:
        )

        expect(response).to redirect_to(admin_order_payments_url(order))
        expect(flash[:success]).to eq "Payment Updated"
      end

      context "when capture_and_complete_order! fails" do
        it "set an error flash message" do
          allow(payment).to receive(:capture_and_complete_order!).and_return(false)

          put(
            "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/" \
            "fire?e=capture_and_complete_order",
            params: {},
            headers:
          )

          expect(response).to redirect_to(admin_order_payments_url(order))
          expect(flash[:error]).to eq "Could not update the payment"
        end
      end

      context "with a VINE voucher", feature: :connected_apps do
        let(:vine_voucher) {
          create(:vine_voucher, code: 'some_code', enterprise: order.distributor, amount: 6)
        }
        let(:vine_voucher_redeemer) { instance_double(Vine::VoucherRedeemerService) }

        before do
          add_voucher_to_order(vine_voucher, order)

          allow(Vine::VoucherRedeemerService).to receive(:new).and_return(vine_voucher_redeemer)
        end

        it "completes the order and redirects to payment page" do
          expect(vine_voucher_redeemer).to receive(:redeem).and_return(true)

          put(
            "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/" \
            "fire?e=capture_and_complete_order",
            params: {},
            headers:
          )

          expect(response).to redirect_to(admin_order_payments_url(order))
          expect(flash[:success]).to eq "Payment Updated"

          expect(order.reload.state).to eq "complete"
        end

        context "when redeeming the voucher fails" do
          it "redirect to payments page" do
            allow(vine_voucher_redeemer).to receive(:redeem).and_return(false)
            allow(vine_voucher_redeemer).to receive(:errors).and_return(
              { redeeming_failed: "Redeeming the voucher failed" }
            )

            put(
              "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/" \
              "fire?e=capture_and_complete_order",
              params: {},
              headers:
            )

            expect(response).to redirect_to(admin_order_payments_url(order))
            expect(flash[:error]).to match "Redeeming the voucher failed"
          end
        end

        context "when an other error happens" do
          it "redirect to payments page" do
            allow(vine_voucher_redeemer).to receive(:redeem).and_return(false)
            allow(vine_voucher_redeemer).to receive(:errors).and_return(
              { vine_api: "There was an error communicating with the API" }
            )

            put(
              "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/" \
              "fire?e=capture_and_complete_order",
              params: {},
              headers:
            )

            expect(response).to redirect_to(admin_order_payments_url(order))
            expect(flash[:error]).to match "There was an error while trying to redeem your voucher"
          end
        end
      end
    end

    context "when something unexpected happen" do
      before do
        return_mocked_payment(payment)
        allow(payment).to receive(:void_transaction!).and_raise(StandardError, "Unexpected !")
      end

      it "log the error message" do
        # The redirect_do also calls Rails.logger.error
        expect(Rails.logger).to receive(:error).with("Unexpected !").ordered
        expect(Rails.logger).to receive(:error).with(/Redirected/).ordered
        expect(Bugsnag).to receive(:notify).with(StandardError)

        put(
          "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/fire?e=void",
          params: {},
          headers: { HTTP_REFERER: admin_order_payments_url(order) }
        )

        expect(flash[:error]).to eq "Unexpected !"
      end

      it "redirect to payments page" do
        put(
          "/admin/orders/#{order.number}/payments/#{order.payments.first.id}/fire?e=void",
          params: {},
          headers:
        )

        expect(response).to redirect_to(admin_order_payments_url(order))
      end
    end
  end

  describe "POST /admin/orders/:order_number/payments/credit_customer" do
    let(:success_response) {
      Orders::CustomerCreditService::Response.new(success: true, message: "Refund successful!")
    }
    let(:customer_credit_service_mock) { instance_double(Orders::CustomerCreditService) }

    before do
      allow(customer_credit_service_mock).to receive(:apply)
      expect(Orders::CustomerCreditService).to receive(:new).and_return(
        customer_credit_service_mock
      )
    end

    it "creates a customer credit payment" do
      expect(customer_credit_service_mock).to receive(:refund).and_return(success_response)

      post("/admin/orders/#{order.number}/payments/credit_customer")
    end

    it "redirect to payments page" do
      expect(customer_credit_service_mock).to receive(:refund).and_return(success_response)

      post("/admin/orders/#{order.number}/payments/credit_customer")

      expect(response).to redirect_to(admin_order_payments_path(order))
      expect(flash[:success]).to eq "Customer has been successfully credited!"
    end

    context "when failing to create payment" do
      let(:failure_response) {
        Orders::CustomerCreditService::Response.new(success: false, message: "Some error")
      }

      it "redirects to payments page" do
        expect(customer_credit_service_mock).to receive(:refund).and_return(failure_response)

        post("/admin/orders/#{order.number}/payments/credit_customer")

        expect(response).to redirect_to(admin_order_payments_path(order))
        expect(flash[:error]).to eq "Some error"
      end
    end
  end

  describe "POST /admin/orders/:order_number/payments/pay_with_credit" do
    let(:customer_credit_service) { instance_double(Orders::CustomerCreditService) }

    context "with a mocked service" do
      before do
        allow(Orders::CustomerCreditService).to receive(:new).and_return(customer_credit_service)
      end

      it "pays the order with credit, on behalf of the current user" do
        success_response = Orders::CustomerCreditService::Response.new(
          success: true, message: "$10.00 of customer credit used to pay this order"
        )
        expect(customer_credit_service).to receive(:pay_order).with(user:)
          .and_return(success_response)

        post("/admin/orders/#{order.number}/payments/pay_with_credit")

        expect(response).to redirect_to(admin_order_payments_path(order))
        expect(flash[:success]).to eq "$10.00 of customer credit used to pay this order"
      end

      context "when the payment fails" do
        it "redirects to payments page with the error" do
          failure_response = Orders::CustomerCreditService::Response.new(
            success: false, message: "Some error"
          )
          expect(customer_credit_service).to receive(:pay_order).and_return(failure_response)

          post("/admin/orders/#{order.number}/payments/pay_with_credit")

          expect(response).to redirect_to(admin_order_payments_path(order))
          expect(flash[:error]).to eq "Some error"
        end
      end

      context "when the user doesn't manage the order's shop" do
        # Created after the order, so the order's products don't use its enterprise as producer
        let(:other_user) { create(:enterprise_user) }

        it "doesn't pay the order" do
          sign_in other_user
          expect(customer_credit_service).not_to receive(:pay_order)

          post("/admin/orders/#{order.number}/payments/pay_with_credit")

          expect(response).to redirect_to(unauthorized_path)
        end
      end
    end

    # Order total is 36.00, including a 10.00 fee for the pending cash payment
    context "when the credit covers part of the balance due" do
      let(:cash_payment) { order.payments.first }

      before { create(:customer_account_transaction, amount: 20, customer: order.customer) }

      it "adds a payment for the remaining amount, " \
         "with the payment method of the voided payment" do
        post("/admin/orders/#{order.number}/payments/pay_with_credit")

        expect(cash_payment.reload.state).to eq "void"
        remainder = order.payments.reload.incomplete.sole
        expect(remainder.payment_method).to eq cash_payment.payment_method
        # The cash payment fee applies again to the remaining amount
        expect(order.reload.total).to eq 36.00
        expect(remainder.amount).to eq 16.00
        expect(order.outstanding_balance.amount).to eq 16.00
      end

      context "when the order is resumed" do
        before { order.update_columns(state: "resumed") }

        it "includes the payment fee in the remaining amount" do
          post("/admin/orders/#{order.number}/payments/pay_with_credit")

          remainder = order.payments.reload.incomplete.sole
          expect(remainder.amount).to eq 16.00
          expect(order.reload.outstanding_balance.amount).to eq 16.00
        end
      end

      context "when the remaining payment can't be added" do
        before do
          allow_any_instance_of(Spree::Admin::PaymentsController)
            .to receive(:add_remaining_payment).and_raise(StandardError, "Remainder error")
        end

        it "doesn't change anything" do
          expect(Alert).to receive(:raise).with(StandardError)

          post("/admin/orders/#{order.number}/payments/pay_with_credit")

          expect(response).to redirect_to(admin_order_payments_path(order))
          expect(flash[:error]).to eq "The payment for the remaining amount could not be " \
                                      "added, so the order wasn't paid with credit. " \
                                      "Nothing has been changed."
          expect(order.payments.reload.customer_credit).to be_empty
          expect(cash_payment.reload.state).to eq "checkout"
          expect(order.customer.credit_balance).to eq 20.00
        end
      end
    end

    context "when the credit covers the balance due" do
      before { create(:customer_account_transaction, amount: 100, customer: order.customer) }

      it "pays with credit and doesn't add another payment" do
        post("/admin/orders/#{order.number}/payments/pay_with_credit")

        credit_payment = order.payments.reload.customer_credit.sole
        expect(credit_payment.state).to eq "completed"
        expect(credit_payment.amount).to eq 26.00
        expect(order.payments.incomplete).to be_empty
        expect(order.reload.payment_state).to eq "paid"
      end
    end
  end

  describe "POST /admin/orders/:order_number/payments/carry_over_balance" do
    let(:customer_credit_service_mock) { instance_double(Orders::CustomerCreditService) }

    before do
      expect(Orders::CustomerCreditService).to receive(:new).and_return(
        customer_credit_service_mock
      )
      allow(customer_credit_service_mock).to receive(:apply)
    end

    it "carries the balance over and redirects to the payments page" do
      success = Orders::CustomerCreditService::Response.new(
        success: true, message: "Balance carried over to next order"
      )
      expect(customer_credit_service_mock).to receive(:carry_balance)
        .with(user: anything).and_return(success)

      post("/admin/orders/#{order.number}/payments/carry_over_balance")

      expect(response).to redirect_to(admin_order_payments_path(order))
      expect(flash[:success]).to eq "Balance carried over to next order"
    end

    context "when the balance can't be carried over" do
      it "redirects to the payments page with an error" do
        failure = Orders::CustomerCreditService::Response.new(success: false, message: "Some error")
        expect(customer_credit_service_mock).to receive(:carry_balance).and_return(failure)

        post("/admin/orders/#{order.number}/payments/carry_over_balance")

        expect(response).to redirect_to(admin_order_payments_path(order))
        expect(flash[:error]).to eq "Some error"
      end
    end
  end

  describe "POST /admin/orders/:order_number/payments/carry_over_balance with an underpaid order" do
    let(:order) { create(:completed_order_with_fees) }

    before do
      payment = order.payments.first
      payment.complete!
      payment.update(amount: order.total - 0.57)
      order.update_order!
    end

    it "marks the order as paid" do
      post("/admin/orders/#{order.number}/payments/carry_over_balance")

      expect(order.reload.payment_state).to eq("paid")
      expect(order.customer.credit_balance).to eq(-0.57)
    end
  end

  def add_voucher_to_order(voucher, order)
    voucher.create_adjustment(voucher.code, order)
    OrderManagement::Order::Updater.new(order).update_voucher
  end

  def return_mocked_payment(payment)
    allow(Spree::Order).to receive(:find_by!).and_return(order)
    allow(order.payments).to receive(:find).with(payment.id.to_s).and_return(payment)
  end
end
