# frozen_string_literal: true

class TagRule < ApplicationRecord
  belongs_to :enterprise
  before_validation :normalize_tag_preferences

  preference :customer_tags, :string, default: ""

  scope :for, ->(enterprise) { where(enterprise_id: enterprise) }
  scope :prioritised, -> { order('priority ASC') }
  scope :exclude_inventory, -> { where.not(type: "TagRule::FilterProducts") }
  scope :exclude_variant, -> { where.not(type: "TagRule::FilterVariants") }

  def self.mapping_for(enterprises)
    self.for(enterprises).each_with_object({}) do |rule, mapping|
      rule.preferred_customer_tags.split(",").each do |tag|
        if mapping[tag]
          mapping[tag][:rules] += 1
        else
          mapping[tag] = { text: tag, rules: 1 }
        end
      end
    end
  end

  # The following method must be overriden in a concrete tagRule
  def tags
    raise NotImplementedError, 'please use concrete TagRule'
  end

  # lowercases the tag preferences supported by each rule type before validation and saving
  private

  def normalize_tag_preferences
    %i[
      customer_tags
      exchange_tags
      payment_method_tags
      shipping_method_tags
      variant_tags
    ].each do |preference|
      getter = "preferred_#{preference}"
      next unless respond_to?(getter)

      value = public_send(getter)
      public_send("#{getter}=", value.downcase) unless value.nil?
    end
  end
end
