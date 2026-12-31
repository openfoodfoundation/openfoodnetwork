# frozen_string_literal: true

# Collect the webhook endpoints configured for a given webhook type by the people
# who manage an order cycle coordinator: its owner and its managers.
#
# Each endpoint gets its own delivery, signed with its own secret, even when
# several endpoints share a url.

class WebhookEndpointsService
  def self.for_coordinator(coordinator, webhook_type:)
    user_ids = [coordinator.owner_id, *coordinator.users.pluck(:id)]

    WebhookEndpoint.where(user_id: user_ids, webhook_type:).order(:id).to_a
  end
end
