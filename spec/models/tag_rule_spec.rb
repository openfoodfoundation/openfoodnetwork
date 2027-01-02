# frozen_string_literal: true

RSpec.describe TagRule do
  describe "validations" do
    it "requires a enterprise" do
      expect(subject).to belong_to(:enterprise)
    end
  end

  # a test that checks both the rule tags and customer tags become lowercase after saving
  # creates and reloads each rule type, then checks what was actually stored in the test database
  describe "tag normalization on save" do
    {
      filter_order_cycles_tag_rule: :exchange_tags,
      filter_payment_methods_tag_rule: :payment_method_tags,
      filter_shipping_methods_tag_rule: :shipping_method_tags,
      filter_products_tag_rule: :variant_tags,
      filter_variants_tag_rule: :variant_tags
    }.each do |factory, tag_preference|
      context "for #{factory}" do
        it "saves rule tags and customer tags in lowercase" do
          rule = create(
            factory,
            "preferred_#{tag_preference}": "MeMbEr,LOCAL",
            preferred_customer_tags: "VIP,ReGuLaR"
          )

          rule.reload

          expect(rule.public_send("preferred_#{tag_preference}")).to eq("member,local")
          expect(rule.preferred_customer_tags).to eq("vip,regular")
        end
      end
    end
  end

  describe '#tags' do
    subject(:rule) { Class.new(TagRule).new }

    it "raises not implemented error" do
      expect{ rule.tags }.to raise_error(NotImplementedError, 'please use concrete TagRule')
    end
  end
end
