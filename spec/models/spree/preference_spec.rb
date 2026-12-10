# frozen_string_literal: true

RSpec.describe Spree::Preference do
  def stored_value(key)
    connection = described_class.connection
    connection.select_value(
      "SELECT value FROM spree_preferences WHERE key = #{connection.quote(key)}"
    )
  end

  it "should require a key" do
    @preference = Spree::Preference.new
    @preference.key = :test
    @preference.value_type = :boolean
    @preference.value = true
    expect(@preference).to be_valid
  end

  describe "type conversion for values" do
    def round_trip_preference(key, value, value_type)
      p = Spree::Preference.new
      p.value = value
      p.value_type = value_type
      p.key = key
      p.save

      Spree::Preference.find_by(key:)
    end

    it ":boolean" do
      value_type = :boolean
      value = true
      key = "boolean_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it "false :boolean" do
      value_type = :boolean
      value = false
      key = "boolean_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it ":integer" do
      value_type = :integer
      value = 10
      key = "integer_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it ":decimal" do
      value_type = :decimal
      value = 1.5
      key = "decimal_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it "incovertible :decimal" do
      value_type = :decimal
      value = "invalid"
      key = "decimal_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it ":string" do
      value_type = :string
      value = "This is a string"
      key = "string_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it ":text" do
      value_type = :text
      value = "This is a string stored as text"
      key = "text_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it ":password" do
      value_type = :password
      value = "This is a password"
      key = "password_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it ":any" do
      value_type = :any
      value = [1, 2]
      key = "any_key"
      pref = round_trip_preference(key, value, value_type)
      expect(pref.value).to eq value
      expect(pref.value_type).to eq value_type.to_s
    end

    it "nil" do
      pref = round_trip_preference("nil_key", nil, :text)
      expect(pref.value).to eq ""
      expect(stored_value("nil_key")).to be_nil
    end
  end

  describe "a legacy value that isn't valid YAML" do
    # Two ": " on one line is invalid YAML
    let(:raw) { "<div>Hours: Tues 9-5. Pickup: at the barn</div>" }
    let!(:preference) {
      described_class.create!(key: "legacy_key", value: "seed", value_type: :text)
    }

    before do
      allow(Alert).to receive(:raise)
      connection = described_class.connection
      connection.exec_update(
        "UPDATE spree_preferences SET value = #{connection.quote(raw)} " \
        "WHERE id = #{preference.id}"
      )
    end

    it "loads the raw string" do
      expect(described_class.find(preference.id).value).to eq raw
    end

    it "reports it to Bugsnag" do
      described_class.find(preference.id).value

      expect(Alert).to have_received(:raise).
        with("Preference value is not valid YAML", anything).at_least(:once)
    end

    # These are valid YAML, but not what was stored.
    ["Hours: 9-5", "*Closed this week*", "2024-01-01", "- Mon\n- Tue",
     "---\nHours: Mon: 9-5"].each do |text|
      it "loads #{text.inspect} as a raw string" do
        connection = described_class.connection
        connection.exec_update(
          "UPDATE spree_preferences SET value = #{connection.quote(text)} " \
          "WHERE id = #{preference.id}"
        )

        expect(described_class.find(preference.id).value).to eq text
      end
    end

    it "reports a marker-prefixed value that isn't valid YAML, and loads it as a raw string" do
      invalid = "---\nHours: Mon: 9-5"
      connection = described_class.connection
      connection.exec_update(
        "UPDATE spree_preferences SET value = #{connection.quote(invalid)} " \
        "WHERE id = #{preference.id}"
      )

      expect(described_class.find(preference.id).value).to eq invalid
      expect(Alert).to have_received(:raise).
        with("Preference value is not valid YAML", preference: hash_including(reason: "Psych::SyntaxError"))
    end

    it "can be saved, which re-encodes it as valid YAML" do
      pref = described_class.find(preference.id)
      pref.value = "new value"
      pref.save!

      expect(YAML.safe_load(stored_value("legacy_key"))).to eq "new value"
      expect(described_class.find(preference.id).value).to eq "new value"
    end
  end
end
