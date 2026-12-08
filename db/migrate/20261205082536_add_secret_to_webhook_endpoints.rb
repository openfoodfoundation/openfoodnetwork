# frozen_string_literal: true

# The secret used to sign deliveries to an endpoint, so the receiver can verify
# that a webhook really came from this OFN instance (HMAC, Standard Webhooks).
#
# Existing endpoints keep a nil secret: their deliveries are not signed until the
# owner generates a secret in Developer settings. There is no backfill because
# signing only works if the receiver knows the secret to verify the signature.
class AddSecretToWebhookEndpoints < ActiveRecord::Migration[7.2]
  def change
    add_column :webhook_endpoints, :secret, :string
  end
end
