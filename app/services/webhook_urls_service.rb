# frozen_string_literal: true

# Collect the webhook urls configured for a given webhook type by the people who
# manage an order cycle coordinator: its owner and its managers.
#
# A url can have more than one endpoint pointing at it, owned by different users.
# Deliveries are deduplicated by url, so each url is returned with the ids of all
# endpoints configured for it, whose secrets sign the one delivery.

class WebhookUrlsService
  def self.for_coordinator(coordinator, webhook_type:)
    # endpoints for coordinator owner
    endpoints = endpoints_for(coordinator.owner, webhook_type)

    # plus endpoints for coordinator manager
    manager_endpoints = coordinator.users.flat_map do |user|
      endpoints_for(user, webhook_type)
    end

    (endpoints + manager_endpoints)
      .group_by(&:url)
      .transform_values { |url_endpoints| url_endpoints.map(&:id).uniq }
  end

  def self.endpoints_for(user, webhook_type)
    user.webhook_endpoints.where(webhook_type:).to_a
  end

  private_class_method :endpoints_for
end
