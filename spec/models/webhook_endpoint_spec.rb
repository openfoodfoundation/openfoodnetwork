# frozen_string_literal: true

RSpec.describe WebhookEndpoint do
  describe "validations" do
    it { is_expected.to validate_presence_of(:url) }
    it {
      is_expected.to validate_inclusion_of(:webhook_type)
        .in_array(%w(order_cycle_opened payment_status_changed order_balance_due))
    }
  end

  describe ".signing_available?" do
    it "is true when database encryption is configured" do
      expect(described_class.signing_available?).to be true
    end

    it "is false without an encryption key" do
      allow(ActiveRecord::Encryption.config).to receive(:primary_key)
        .and_raise(ActiveRecord::Encryption::Errors::Configuration)

      expect(described_class.signing_available?).to be false
    end

    it "is false without a key derivation salt" do
      allow(ActiveRecord::Encryption.config).to receive(:key_derivation_salt).and_return(nil)

      expect(described_class.signing_available?).to be false
    end
  end

  describe "secret" do
    subject(:endpoint) {
      create(:user).webhook_endpoints.create!(url: "https://url",
                                              webhook_type: "order_cycle_opened")
    }

    it "generates a secret when the endpoint is created" do
      expect(endpoint.secret).to match(%r{\Awhsec_[A-Za-z0-9+/]{43}=\z})
    end

    it "uses a 32 byte random key, encoded as base64" do
      key = Base64.strict_decode64(endpoint.secret.delete_prefix("whsec_"))

      expect(key.bytesize).to eq 32
    end

    it "is encrypted at rest" do
      expect(endpoint.ciphertext_for(:secret)).not_to include endpoint.secret
    end

    it "generates a different secret for each endpoint" do
      other_endpoint = create(:user).webhook_endpoints.create!(
        url: "https://url", webhook_type: "order_cycle_opened"
      )

      expect(endpoint.secret).not_to eq other_endpoint.secret
    end

    it "replaces the supplied secret so creators can't choose it" do
      endpoint = create(:user).webhook_endpoints.create!(
        url: "https://url", webhook_type: "order_cycle_opened",
        secret: "whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw"
      )

      expect(endpoint.secret).not_to eq "whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw"
    end

    it "replaces the secret with a new one" do
      old_secret = endpoint.secret

      endpoint.generate_secret
      endpoint.save!

      expect(endpoint.reload.secret).not_to eq old_secret
    end

    context "when signing isn't available" do
      before { allow(described_class).to receive(:signing_available?).and_return(false) }

      it "creates the endpoint without a secret" do
        expect(endpoint.reload.secret).to be_nil
      end
    end
  end
end
