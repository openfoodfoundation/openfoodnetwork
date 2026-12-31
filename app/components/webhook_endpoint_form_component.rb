# frozen_string_literal: true

class WebhookEndpointFormComponent < ViewComponent::Base
  def initialize(webhooks:, webhook_type:)
    @webhooks = webhooks
    @webhook_type = webhook_type
  end

  private

  attr_reader :webhooks, :webhook_type

  # The webhook types we can send test data for.
  def testable?
    webhook_type.in?(%w(payment_status_changed order_balance_due))
  end

  def signing_available?
    WebhookEndpoint.signing_available?
  end

  # The name of the read-only field showing the endpoint's secret.
  def secret_field_name(webhook_endpoint)
    "webhook_endpoint_secret_#{webhook_endpoint.id}"
  end

  # Endpoints configured before signing was introduced have no secret to replace.
  def secret_action_label(webhook_endpoint)
    if webhook_endpoint.secret.present?
      I18n.t("components.webhook_endpoint_form.secret.regenerate")
    else
      I18n.t("components.webhook_endpoint_form.secret.generate")
    end
  end

  # Replacing a secret breaks receivers until they get the new one, so ask first.
  def secret_action_data(webhook_endpoint)
    return {} if webhook_endpoint.secret.blank?

    { confirm: I18n.t("components.webhook_endpoint_form.secret.confirm") }
  end
end
