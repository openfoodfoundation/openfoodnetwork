# frozen_string_literal: true

# Records a webhook url to send notifications to
class WebhookEndpoint < ApplicationRecord
  WEBHOOK_TYPES = %w(order_cycle_opened payment_status_changed order_balance_due).freeze

  # A secret is the Standard Webhooks prefix followed by the base64 encoded key
  # that signs deliveries to this endpoint.
  SECRET_PREFIX = "whsec_"

  encrypts :secret

  validates :url, presence: true
  validates :webhook_type, presence: true, inclusion: { in: WEBHOOK_TYPES }

  before_create :generate_secret

  scope :order_cycle_opened, -> { where(webhook_type: "order_cycle_opened") }
  scope :payment_status, -> { where(webhook_type: "payment_status_changed") }
  scope :order_balance_due, -> { where(webhook_type: "order_balance_due") }

  # Endpoints created before signing was introduced have no secret yet, so the
  # user can generate one here.
  def self.generate_secret
    "#{SECRET_PREFIX}#{Base64.strict_encode64(SecureRandom.bytes(32))}"
  end

  # Replace the secret. Receivers need the new secret to keep verifying
  # deliveries, so the old one is useless as soon as this is saved.
  def regenerate_secret
    self.secret = self.class.generate_secret
  end

  private

  # Every new endpoint gets a secret, never one supplied by the creator.
  def generate_secret
    self.secret = self.class.generate_secret
  end
end
