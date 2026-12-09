# frozen_string_literal: true

module Spree
  class Preference < ApplicationRecord
    # Some legacy rows hold a raw string that was never YAML-encoded. Every value written
    # by Rails starts with the YAML document marker ("---"), so anything else is returned
    # as it is, and so is a marker-prefixed value that still can't be parsed.
    # EncodeLegacyPreferenceValuesAsYaml re-encodes those rows, so reaching either
    # fallback means something wrote an invalid value and is reported to Bugsnag.
    # Saving writes the value back as valid YAML.
    class LenientYAMLColumn < ActiveRecord::Coders::YAMLColumn
      def load(payload)
        return super if payload.blank?
        return unreadable(payload, "missing YAML marker") unless payload.start_with?("---")

        super
      rescue Psych::Exception => e
        unreadable(payload, e.class.name)
      end

      private

      def unreadable(payload, reason)
        Alert.raise(
          "Preference value is not valid YAML",
          { preference: { reason:, length: payload.length } }
        )
        payload
      end
    end

    serialize :value, coder: LenientYAMLColumn
    validates :key, presence: true
    validates :value_type, presence: true

    scope :valid, -> {
      where(Spree::Preference.arel_table[:key].not_eq(nil)).
        where(Spree::Preference.arel_table[:value_type].not_eq(nil))
    }

    # The type conversions here should match
    # the ones in spree::preferences::preferrable#convert_preference_value
    def value
      if self[:value_type].present?
        case self[:value_type].to_sym
        when :string, :text, :password
          self[:value].to_s
        when :decimal
          BigDecimal(self[:value].to_s, exception: false)&.round(2, BigDecimal::ROUND_HALF_UP) ||
            self[:value]
        when :integer
          self[:value].to_i
        when :boolean
          !(self[:value].to_s =~ /^[t|1]/i).nil?
        else
          self[:value].is_a?(String) ? YAML.safe_load(self[:value]) : self[:value]
        end
      else
        self[:value]
      end
    end
  end
end
