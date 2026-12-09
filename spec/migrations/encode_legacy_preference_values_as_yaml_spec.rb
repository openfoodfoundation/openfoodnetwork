# frozen_string_literal: true

require_relative '../../db/migrate/20260901000000_encode_legacy_preference_values_as_yaml'

RSpec.describe EncodeLegacyPreferenceValuesAsYaml, type: :migration do
  subject(:migration) { described_class.new }

  def create_preference(key, stored_value)
    preference = Spree::Preference.create!(key:, value: "seed", value_type: :text)
    connection = ActiveRecord::Base.connection
    connection.exec_update(
      "UPDATE spree_preferences SET value = #{connection.quote(stored_value)} " \
      "WHERE id = #{preference.id}"
    )
    preference.id
  end

  def stored_value(id)
    ActiveRecord::Base.connection.select_value(
      "SELECT value FROM spree_preferences WHERE id = #{id}"
    )
  end

  before { allow(Alert).to receive(:raise) }

  it "encodes raw strings as YAML, keeping the text as it was" do
    ["<div>Hours: Tues 9-5. Pickup: at the barn</div>", "Hours: 9-5", "2024-01-01", ""].
      each_with_index do |raw, index|
      id = create_preference("legacy_#{index}", raw)

      migration.up

      expect(YAML.safe_load(stored_value(id))).to eq raw
      expect(Spree::Preference.find(id).value).to eq raw
    end
  end

  it "leaves values that are already YAML untouched" do
    id = create_preference("encoded_key", "--- 10\n")

    migration.up

    expect(stored_value(id)).to eq "--- 10\n"
  end

  it "leaves NULL values untouched" do
    id = create_preference("null_key", "seed")
    ActiveRecord::Base.connection.exec_update(
      "UPDATE spree_preferences SET value = NULL WHERE id = #{id}"
    )

    migration.up

    expect(stored_value(id)).to be_nil
  end
end
