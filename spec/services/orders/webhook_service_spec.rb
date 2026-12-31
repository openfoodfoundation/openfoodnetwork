# frozen_string_literal: true

RSpec.describe Orders::WebhookService do
  let(:order_cycle) { create(:simple_order_cycle) }
  let(:order) { create(:completed_order_with_totals, order_cycle:) }
  let!(:payment) { create(:payment, order:) }

  before { order.payments.reload }

  subject { described_class.create_balance_due_job(order:) }

  describe "creating payloads" do
    context "with order cycle coordinator owner webhook endpoints configured" do
      let!(:endpoint) {
        order.order_cycle.coordinator.owner.webhook_endpoints.order_balance_due.create!(
          url: "http://coordinator.payment.url"
        )
      }

      it "enqueues an order.balance_due delivery for the coordinator owner" do
        expect{ subject }
          .to enqueue_job(WebhookDeliveryJob).exactly(1).times
          .with("http://coordinator.payment.url", "order.balance_due", any_args)
      end

      it "includes the order, amount due and payment method in the payload" do
        data = {
          order: {
            number: order.number,
            email: order.email,
            total: order.total,
            currency: order.currency,
            outstanding_balance: order.new_outstanding_balance
          },
          payment_method: {
            id: payment.payment_method.id,
            name: payment.payment_method.name
          }
        }

        expect{ subject }
          .to enqueue_job(WebhookDeliveryJob).exactly(1).times
          .with("http://coordinator.payment.url", "order.balance_due", hash_including(data),
                hash_including(endpoint_id: endpoint.id))
      end

      context "with coordinator managers with webhook endpoints configured" do
        let(:user1) { create(:user) }
        let(:user2) { create(:user) }

        before do
          coordinator = order.order_cycle.coordinator
          coordinator.users << user1
          coordinator.users << user2
        end

        it "enqueues a delivery for every configured endpoint, even with the same url" do
          shared_endpoint = user1.webhook_endpoints.order_balance_due.create!(
            url: "http://coordinator.payment.url"
          )
          user2.webhook_endpoints.order_balance_due.create!(url: "http://user2.payment.url")

          expect{ subject }
            .to enqueue_job(WebhookDeliveryJob)
            .with("http://coordinator.payment.url", "order.balance_due", anything,
                  hash_including(endpoint_id: endpoint.id))
            .and enqueue_job(WebhookDeliveryJob)
            .with("http://coordinator.payment.url", "order.balance_due", anything,
                  hash_including(endpoint_id: shared_endpoint.id))
            .and enqueue_job(WebhookDeliveryJob)
            .with("http://user2.payment.url", "order.balance_due", any_args)
        end
      end
    end

    context "with no webhook configured" do
      it "does not enqueue a delivery" do
        expect{ subject }.not_to enqueue_job(WebhookDeliveryJob)
      end
    end

    # Customer credit is applied before the customer picks a payment method, so an
    # order can carry both when it's placed.
    context "with a customer credit payment" do
      let!(:credit_payment) {
        create(:payment, order:, payment_method: Spree::PaymentMethod.customer_credit,
                         skip_source_validation: true, source: nil)
      }
      let!(:chosen_payment) { create(:payment, order:) }
      let!(:endpoint) {
        order.order_cycle.coordinator.owner.webhook_endpoints.order_balance_due.create!(
          url: "http://coordinator.payment.url"
        )
      }

      before { order.payments.reload }

      it "reports the payment method the customer chose, not the credit" do
        expect{ subject }
          .to enqueue_job(WebhookDeliveryJob).exactly(1).times
          .with("http://coordinator.payment.url", "order.balance_due",
                hash_including("payment_method" => {
                                 "id" => chosen_payment.payment_method.id,
                                 "name" => chosen_payment.payment_method.name
                               }),
                hash_including(endpoint_id: endpoint.id))
      end
    end

    context "without a payment to report" do
      before do
        order.payments.destroy_all
        order.order_cycle.coordinator.owner.webhook_endpoints.order_balance_due.create!(
          url: "http://coordinator.payment.url"
        )
      end

      it "does not enqueue a delivery" do
        expect{ subject }.not_to enqueue_job(WebhookDeliveryJob)
      end
    end

    context "with only a payment status webhook configured" do
      it "does not enqueue a delivery" do
        order.order_cycle.coordinator.owner.webhook_endpoints.payment_status.create!(
          url: "http://coordinator.payment.url"
        )

        expect{ subject }.not_to enqueue_job(WebhookDeliveryJob)
      end
    end
  end
end
