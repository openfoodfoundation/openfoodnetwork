# frozen_string_literal: true

require "faraday"
require "private_address_check"
require "private_address_check/tcpsocket_ext"

# Deliver a webhook payload
# As a delayed job, it can run asynchronously and handle retries.
class WebhookDeliveryJob < ApplicationJob
  # General failed request error that we're going to use to signal
  # the job runner to retry our webhook worker.
  class FailedWebhookRequestError < StandardError; end

  queue_as :default

  def perform(url, event, payload, at: Time.zone.now, endpoint_id: nil)
    body = {
      id: job_id,
      event:,
      at: at.to_s,
      data: payload,
    }

    # The secret signs the delivery, so it must not be a job argument, which
    # would store it in the job queue. We load it here instead.
    secret = WebhookEndpoint.find_by(id: endpoint_id)&.secret

    # Request user-submitted url, preventing any private connections being made
    # (SSRF).
    # This method may allow the socket to open, but is necessary in order to
    # protect from TOC/TOU.
    # Note that private_address_check provides some methods for pre-validating,
    # but they're not as comprehensive and so unnecessary here. Simply
    # momentarily opening sockets probably can't cause DoS or other damage.
    PrivateAddressCheck.only_public_connections do
      notify_endpoint(url, body, secret)
    end
  end

  def notify_endpoint(url, body, secret = nil)
    json = body.to_json

    connection = Faraday.new(
      request: { timeout: 30 },
      headers: {
        'User-Agent' => 'openfoodnetwork_webhook/1.0',
        'Content-Type' => 'application/json',
      }.merge(signature_headers(body[:id], json, secret))
    )
    response = connection.post(url, json)

    # Raise a failed request error and let job runner handle retrying.
    # In theory, only 5xx errors should be retried, but who knows.
    raise FailedWebhookRequestError, response.status.to_s unless response.success?

    response.body
  end

  private

  # Headers defined by the Standard Webhooks specification. A delivery without a
  # secret can't be signed and carries none of these headers.
  def signature_headers(id, body, secret)
    return {} if secret.blank?

    timestamp = Time.zone.now.to_i

    {
      "webhook-id" => id,
      "webhook-timestamp" => timestamp.to_s,
      "webhook-signature" => WebhookSignature.generate(secret:, id:, timestamp:, body:),
    }
  end
end
