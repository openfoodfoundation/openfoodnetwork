# frozen_string_literal: true

# Preference values are stored as YAML, but some legacy rows hold a raw string that was
# never encoded. Re-encode them so every row is valid YAML. The raw string is written as
# it is, without parsing it first, so text like "Hours: 9-5" stays text.
# Rows that start with the YAML marker ("---") are left alone.
class EncodeLegacyPreferenceValuesAsYaml < ActiveRecord::Migration[7.2]
  class Preference < ActiveRecord::Base
    self.table_name = "spree_preferences"
  end

  def up
    Preference.where.not(value: nil).where.not("value LIKE '---%'").find_each do |preference|
      preference.update_columns(value: YAML.dump(preference.value))
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
