# frozen_string_literal: true

module AttachmentChangesValidation
  extend ActiveSupport::Concern

  private

  # True when the named attachment was added, replaced or removed in the current
  # save. Used to skip validation (and the blob download it triggers) for
  # attachments that have not changed. See issue #14801.
  def attachment_changed?(name)
    attachment_changes.key?(name.to_s)
  end
end
