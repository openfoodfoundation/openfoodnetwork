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

  before_create :generate_secret, if: -> { self.class.signing_available? }

  scope :order_cycle_opened, -> { where(webhook_type: "order_cycle_opened") }
  scope :payment_status, -> { where(webhook_type: "payment_status_changed") }
  scope :order_balance_due, -> { where(webhook_type: "order_balance_due") }

  # Secrets are stored encrypted. An instance without Active Record encryption
  # keys can't store them: its endpoints get no secret and their deliveries are
  # not signed, as before signing was introduced.
  def self.signing_available?
    config = ActiveRecord::Encryption.config
    config.primary_key.present? && config.key_derivation_salt.present?
  rescue ActiveRecord::Encryption::Errors::Configuration
    false
  end

  # A new secret to sign deliveries with. On create, it replaces any secret
  # given by the creator. Later, it replaces the current secret: receivers need
  # the new one to keep verifying deliveries.
  def generate_secret
    self.secret = "#{SECRET_PREFIX}#{Base64.strict_encode64(SecureRandom.bytes(32))}"
  end
end
