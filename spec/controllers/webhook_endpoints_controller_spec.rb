# frozen_string_literal: false

require 'open_food_network/order_cycle_permissions'

RSpec.describe WebhookEndpointsController do
  let(:user) { create(:admin_user) }

  before { allow(controller).to receive(:spree_current_user) { user } }

  describe "#create" do
    it "creates a webhook_endpoint" do
      expect {
        spree_post :create, { url: "https://url", webhook_type: "order_cycle_opened" }
      }.to change {
        user.webhook_endpoints.count
      }.by(1)

      expect(flash[:success]).to be_present
      expect(flash[:error]).to be_blank
      webhook = user.webhook_endpoints.first
      expect(webhook.url).to eq "https://url"
      expect(webhook.webhook_type).to eq "order_cycle_opened"
    end

    it "generates a secret to sign deliveries with" do
      spree_post :create, { url: "https://url", webhook_type: "order_cycle_opened" }

      expect(user.webhook_endpoints.first.secret).to match(/\Awhsec_/)
    end

    it "shows error if parameters not specified" do
      expect {
        spree_post :create, { url: "" }
      }.not_to change {
        user.webhook_endpoints.count
      }

      expect(flash[:success]).to be_blank
      expect(flash[:error]).to be_present
    end

    it "redirects back to referrer" do
      spree_post :create, { url: "https://url", webhook_type: "order_cycle_opened" }

      expect(response).to redirect_to "/account#/developer_settings"
    end
  end

  describe "#destroy" do
    let!(:webhook_endpoint) {
      user.webhook_endpoints.create(url: "https://url", webhook_type: "order_cycle_opened")
    }

    it "destroys a webhook_endpoint" do
      webhook_endpoint2 = user.webhook_endpoints.create!(url: "https://url2",
                                                         webhook_type: "order_cycle_opened")

      expect {
        spree_delete :destroy, { id: webhook_endpoint.id }
      }.to change {
        user.webhook_endpoints.count
      }.by(-1)

      expect(flash[:success]).to be_present
      expect(flash[:error]).to be_blank

      expect{ webhook_endpoint.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect(webhook_endpoint2.reload).to be_present
    end

    it "redirects back to developer settings tab" do
      spree_delete :destroy, id: webhook_endpoint.id

      expect(response).to redirect_to "/account#/developer_settings"
    end
  end

  describe "#regenerate_secret" do
    let(:webhook_endpoint) {
      user.webhook_endpoints.create(url: "https://url", webhook_type: "order_cycle_opened")
    }
    let(:old_secret) { webhook_endpoint.secret }

    subject { spree_post :regenerate_secret, id: webhook_endpoint.id }

    it "replaces the secret" do
      expect { subject }.to change { webhook_endpoint.reload.secret }.from(old_secret)
      expect(flash[:success]).to eq "Webhook secret replaced. " \
                                    "Receivers need the new secret to verify deliveries."
    end

    it "generates a secret for an endpoint created before signing" do
      webhook_endpoint.update_column(:secret, nil)

      expect { subject }.to change { webhook_endpoint.reload.secret }.from(nil)
      expect(flash[:success]).to eq "Webhook secret generated. " \
                                    "Receivers need it to verify deliveries."
    end

    it "redirects back to developer settings tab" do
      subject

      expect(response).to redirect_to "/account#/developer_settings"
    end

    it "shows an error when the endpoint can't be saved" do
      # An endpoint whose type is no longer supported is invalid.
      webhook_endpoint.update_column(:webhook_type, "unsupported_type")

      expect { subject }.not_to change { webhook_endpoint.reload.secret }
      expect(flash[:success]).to be_blank
      expect(flash[:error]).to eq "Webhook secret failed to generate"
      expect(response).to redirect_to "/account#/developer_settings"
    end

    it "refuses when signing isn't available" do
      allow(WebhookEndpoint).to receive(:signing_available?).and_return(false)

      expect { subject }.not_to change { webhook_endpoint.reload.secret }
      expect(flash[:error]).to eq "Webhook signing is not available on this server."
      expect(response).to redirect_to "/account#/developer_settings"
    end

    it "only changes the current user's endpoints" do
      other_endpoint = create(:user).webhook_endpoints.create!(
        url: "https://other.url", webhook_type: "order_cycle_opened"
      )

      expect { spree_post :regenerate_secret, id: other_endpoint.id }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "#test" do
    let(:webhook_endpoint) {
      user.webhook_endpoints.create(url: "https://url", webhook_type: "payment_status_changed" )
    }

    subject { spree_post :test, id: webhook_endpoint.id, format: :turbo_stream }

    it "enqueus a webhook job" do
      expect { subject }.to enqueue_job(WebhookDeliveryJob).exactly(1).times
        .with("https://url", "payment.completed", anything,
              hash_including(endpoint_id: webhook_endpoint.id))
    end

    it "shows a success mesage" do
      subject

      expect(flash[:success]).to eq "Some test data will be sent to the webhook url"
    end

    context "with an order balance due endpoint" do
      let(:webhook_endpoint) {
        user.webhook_endpoints.create(url: "https://url", webhook_type: "order_balance_due")
      }

      it "enqueues a webhook job with the order balance due test data" do
        expect { subject }.to enqueue_job(WebhookDeliveryJob).exactly(1).times
          .with("https://url", "order.balance_due", anything,
                hash_including(endpoint_id: webhook_endpoint.id))
      end

      it "describes the payload an integration will receive" do
        payload = Orders::WebhookPayload.test_data.to_hash

        expect(payload[:order]).to include("number", "email", "outstanding_balance")
        expect(payload[:payment_method].keys).to contain_exactly("id", "name")
      end
    end

    context "with a webhook type we have no test data for" do
      let(:webhook_endpoint) {
        user.webhook_endpoints.create(url: "https://url", webhook_type: "order_cycle_opened")
      }

      it "does not enqueue a webhook job" do
        expect { subject }.not_to enqueue_job(WebhookDeliveryJob)
      end

      it "shows an error message" do
        subject

        expect(flash[:error]).to eq "There is no test data for this webhook type"
      end
    end
  end
end
