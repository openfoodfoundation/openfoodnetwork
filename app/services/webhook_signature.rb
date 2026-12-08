# frozen_string_literal: true

require "base64"
require "openssl"

# Signs a webhook delivery so that the receiver can verify that it was sent by us
# and not by someone else, following the Standard Webhooks specification:
# https://github.com/standard-webhooks/standard-webhooks/blob/main/spec/standard-webhooks.md
class WebhookSignature
  # The signature of one secret, as one entry of the webhook-signature header.
  def self.generate(secret:, id:, timestamp:, body:)
    key = Base64.strict_decode64(secret.delete_prefix(WebhookEndpoint::SECRET_PREFIX))
    digest = OpenSSL::HMAC.digest("SHA256", key, "#{id}.#{timestamp}.#{body}")

    "v1,#{Base64.strict_encode64(digest)}"
  end
end
