# frozen_string_literal: true

# Keeps track of permissions which have been revoked from an enterprise relationship.
# Reports use this to keep showing orders which were placed while the permission existed.
class EnterpriseRelationshipPermissionHistory < ApplicationRecord
  belongs_to :parent, class_name: 'Enterprise'
  belongs_to :child, class_name: 'Enterprise'

  def self.record(parent_id:, child_id:, names:)
    names.each do |name|
      history = find_or_initialize_by(parent_id:, child_id:, name:)
      history.revoked_at = Time.zone.now
      history.save!
    end
  end
end
