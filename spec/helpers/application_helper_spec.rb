# frozen_string_literal: true

RSpec.describe ApplicationHelper do
  describe "#feature?" do
    it "takes several actors" do
      user = Spree::User.new(id: 4)
      enterprise = Enterprise.new(id: 5)

      expect(helper.feature?(:foo, user, enterprise)).to eq false
    end
  end

  describe "#html_lang" do
    it "converts the locale to a BCP 47 language tag" do
      I18n.with_locale(:en_AU) { expect(helper.html_lang).to eq "en-AU" }
    end

    it "keeps locales without a region" do
      I18n.with_locale(:en) { expect(helper.html_lang).to eq "en" }
    end
  end

  describe "#product_grid_view?" do
    let(:user) { create(:user) }

    before { allow(helper).to receive(:spree_current_user).and_return user }

    it "is off by default" do
      expect(helper.product_grid_view?).to be false
    end

    it "is on for a user with the grid view" do
      Flipper.enable_actor(:product_grid_view, user)

      expect(helper.product_grid_view?).to be true
    end

    it "brings the Turbo cart with it" do
      Flipper.enable_actor(:product_grid_view, user)

      expect(helper.use_turbo_cart?).to be true
    end
  end

  describe "#language_meta_tags" do
    let(:request) { double("request", host_with_port: "test.host", protocol: "http://") }
    before do
      allow(helper).to receive(:request).and_return(request)
    end

    context "when there is more than one available locale" do
      before do
        allow(I18n).to receive(:available_locales) { ["en", "es", "pt"] }
      end

      it "displays a language tag for each available locale" do
        expect(language_meta_tags).to include('<link hreflang="en" href="http://test.host/locales/en">')
        expect(language_meta_tags).to include('<link hreflang="es" href="http://test.host/locales/es">')
        expect(language_meta_tags).to include('<link hreflang="pt" href="http://test.host/locales/pt">')
      end
    end

    context "when there is only one available locale" do
      before do
        allow(I18n).to receive(:available_locales) { ["en"] }
      end

      it "doesn't include any language tags" do
        expect(language_meta_tags).to be_nil
      end
    end

    context "when the availables locales have regional variations" do
      before do
        allow(I18n).to receive(:available_locales) { ["fr_CA", "en_CA"] }
      end

      it "includes the region code in the :hreflang attribute" do
        expect(language_meta_tags).to include('<link hreflang="fr-ca" href="http://test.host/locales/fr_CA">')
        expect(language_meta_tags).to include('<link hreflang="en-ca" href="http://test.host/locales/en_CA">')
      end
    end
  end

  describe "#cache_with_locale" do
    let(:available_locales) { ["en", "es"] }
    let(:current_locale) { "es" }
    let(:locale_digest) { "8a7s5dfy28u0as9du" }
    let(:options) { { expires_in: 10.seconds } }

    before do
      allow(I18n).to receive(:available_locales) { available_locales }
      allow(I18n).to receive(:locale) { current_locale }
      allow(I18nDigests).to receive(:for_locale) { locale_digest }
    end

    it "passes key, options, and block to #cache method with locale and locale digest appended" do
      expect(helper).to receive(:cache_key_with_locale).
        with("test-key", current_locale).and_return(["test-key", current_locale, locale_digest])

      expect(helper).to receive(:cache).
        with(["test-key", current_locale, locale_digest], options) do |&block|
          expect(block.call).to eq("cached content")
        end

      helper.cache_with_locale "test-key", options do
        "cached content"
      end
    end
  end

  describe "#cache_key_with_locale" do
    let(:en_digest) { "asd689asy0239" }
    let(:es_digest) { "9d8tu23oirhad" }

    before { allow(I18nDigests).to receive(:for_locale).with("en") { en_digest } }
    before { allow(I18nDigests).to receive(:for_locale).with(:en) { en_digest } }
    before { allow(I18nDigests).to receive(:for_locale).with("es") { es_digest } }

    it "appends locale and digest to a single key" do
      expect(
        helper.cache_key_with_locale("single-key", "en")
      ).to eq(["single-key", :v3, "en", en_digest, en_digest])
    end

    it "appends locale and digest to multiple keys" do
      expect(
        helper.cache_key_with_locale(["array", "of", "keys"], "es")
      ).to eq(["array", "of", "keys", :v3, "es", es_digest, en_digest])
    end
  end
end
