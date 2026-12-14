# frozen_string_literal: true

RSpec.describe EnterpriseOverlayComponent, type: :component do
  subject(:render_overlay) do
    render_inline(described_class.new(enterprise:, cart_shop:, cart_empty:))
  end

  let(:cart_shop) { nil }
  let(:cart_empty) { true }

  describe "a producer" do
    let(:enterprise) {
      create(:supplier_enterprise, name: "Fred's <b>Farm</b>", long_description:)
    }
    let(:long_description) { "<p>Fine veg</p><p>See <a href='https://example.net'>us</a></p>" }

    it "tells about itself" do
      render_overlay

      heading_id = "enterprise-overlay-#{enterprise.id}-name"
      expect(page).to have_css "[role=dialog][aria-labelledby='#{heading_id}']"
      expect(page).to have_css "h3##{heading_id}", text: "Fred's <b>Farm</b>"
      expect(page).not_to have_link "Fred's <b>Farm</b>"
      expect(page).to have_css ".enterprise-overlay-address", text: enterprise.address.address_part2
      expect(page).to have_css ".enterprise-overlay-description p", text: "Fine veg"
      expect(page).to have_css "[data-controller=add-blank-to-link] a", text: "us"
      expect(page).to have_button "Close"
    end

    it "lists the categories and properties of its products" do
      taxon = create(:taxon, name: "Vegetables")
      product = create(:product, enterprise_id: enterprise.id, primary_taxon: taxon)
      product.set_property("Organic", "NASAA 12345")
      enterprise.producer_properties.create!(property_name: "Chemical free", value: "Yes")
      enterprise.producer_properties.create!(property_name: "Organic", value: "Yes")

      render_overlay

      expect(page).to have_css ".enterprise-overlay-tags li", count: 3
      expect(page).to have_css ".enterprise-overlay-tags li", text: "Vegetables"
      expect(page).to have_css ".enterprise-overlay-tags li", text: "Organic"
      expect(page).to have_css ".enterprise-overlay-tags li", text: "Chemical free"
    end

    it "shows its images" do
      enterprise.update!(
        logo: Rack::Test::UploadedFile.new("spec/fixtures/files/logo.png", "image/png"),
        promo_image: Rack::Test::UploadedFile.new("spec/fixtures/files/promo.png", "image/png"),
      )

      render_overlay

      expect(page).to have_css "img.enterprise-overlay-promo"
      expect(page).to have_css "img.enterprise-overlay-logo[alt='Logo of Fred\\'s <b>Farm</b>']"
      expect(page).not_to have_css ".no-image"
    end

    it "leaves out what it doesn't have" do
      enterprise.update!(long_description: "", email_address: "", website: "", phone: "",
                         whatsapp_phone: "")

      render_overlay

      expect(page).to have_css ".enterprise-overlay-hero.no-image"
      expect(page).not_to have_css "img"
      expect(page).not_to have_css ".enterprise-overlay-description"
      expect(page).not_to have_css ".enterprise-overlay-tags"
      expect(page).not_to have_css ".enterprise-overlay-contact"
      expect(page).not_to have_css ".enterprise-overlay-shop"
      expect(page).not_to have_css ".enterprise-overlay-shops"
    end

    it "tells how to contact it" do
      enterprise.update!(
        phone: "0400 111 222", whatsapp_phone: "+61 400 333 444",
        email_address: "fred@example.org", website: "https://www.fredsfarm.example",
        twitter: "fredsfarm", facebook: "facebook.com/fred", linkedin: "linkedin.com/fred",
        instagram: "fredsfarm"
      )

      render_overlay

      expect(page).to have_content "Contact"
      expect(page).to have_content "0400 111 222"
      expect(page).to have_link "+61 400 333 444", href: "https://wa.me/61400333444"
      expect(page).to have_link "www.fredsfarm.example", href: "http://www.fredsfarm.example"

      # Only there backwards, to keep it from bots.
      expect(page.native.to_html).not_to include "fred@example.org"
      expect(page).to have_css(
        "a[data-obfuscated-email-reversed-value='gro.elpmaxe@derf'] span.email",
        text: "gro.elpmaxe@derf"
      )

      expect(page).to have_content "Follow"
      expect(page).to have_css social_link("Twitter", "http://www.twitter.com/fredsfarm")
      expect(page).to have_css social_link("Facebook", "http://facebook.com/fred")
      expect(page).to have_css social_link("LinkedIn", "http://linkedin.com/fred")
      expect(page).to have_css social_link("Instagram", "http://www.instagram.com/fredsfarm")
    end

    def social_link(network, href)
      "a[aria-label=\"Fred's <b>Farm</b> on #{network}\"][href='#{href}']"
    end

    describe "shops selling its products" do
      let(:open_shop) { create(:distributor_enterprise, with_payment_and_shipping: true) }
      let(:closed_shop) { create(:distributor_enterprise) }
      let(:hidden_shop) { create(:distributor_enterprise, visible: "hidden") }

      before do
        create(:simple_order_cycle, distributors: [open_shop])
        [open_shop, closed_shop, hidden_shop].each do |shop|
          create(:enterprise_relationship, parent: enterprise, child: shop)
        end
      end

      it "lists the shops, open ones first" do
        # Reversed by name, to test the order by being open.
        open_shop.update!(name: "Shop Z")
        closed_shop.update!(name: "Shop A")

        render_overlay

        expect(page).to have_content "Shop for Fred's <b>Farm</b> products at"
        links = page.all(".enterprise-overlay-shops a")
        expect(links.map(&:text)).to eq [
          "Shop Z (Open) #{open_shop.address.address_part2}",
          "Shop A (Closed) #{closed_shop.address.address_part2}",
        ]
        expect(links.first[:href]).to eq "/#{open_shop.permalink}/shop#/shop_panel"
      end

      it "doesn't list itself when it has a shop of its own" do
        enterprise.update!(sells: "own")

        render_overlay

        expect(page).to have_css ".enterprise-overlay-shops li", count: 2
        expect(page).not_to have_css ".enterprise-overlay-shops li", text: enterprise.name
      end
    end

    it "only links to its own shop when it is the only one" do
      enterprise.update!(sells: "own")

      render_overlay

      expect(page).to have_css ".enterprise-overlay-shop"
      expect(page).not_to have_css ".enterprise-overlay-shops"
    end
  end

  describe "a shop" do
    let(:enterprise) { create(:distributor_enterprise, name: "Green Grocer") }

    it "links to the shop" do
      render_overlay

      expect(page).to have_link "Green Grocer", href: "/#{enterprise.permalink}/shop"
      expect(page).to have_content "Shop now at"
      expect(page).to have_link "Green Grocer (Closed)",
                                href: "/#{enterprise.permalink}/shop#/shop_panel"
      expect(page).not_to have_css ".enterprise-overlay-tags"
    end

    it "tells how it gets orders to shoppers" do
      create(:shipping_method_with, :pickup, distributors: [enterprise])
      create(:shipping_method_with, :delivery, distributors: [enterprise])

      render_overlay

      expect(page).to have_content "Delivery options: Pickup, Delivery"
    end

    it "only tells about the ways it has" do
      create(:shipping_method_with, :delivery, distributors: [enterprise])

      render_overlay

      expect(page).to have_content "Delivery options: Delivery"
      expect(page).not_to have_content "Pickup"
    end

    context "when the cart is at another shop" do
      let(:cart_shop) { create(:distributor_enterprise) }

      it "offers to change the shop" do
        render_overlay

        expect(page).to have_content "Change shop to"
        expect(page).not_to have_css "[data-confirm]"
      end

      context "with items in it" do
        let(:cart_empty) { false }

        it "asks before emptying the cart" do
          render_overlay

          expect(page).to have_css "a[data-confirm]", count: 2
        end
      end
    end

    it "opens shops in a new tab within an embedded shopfront" do
      render_inline(described_class.new(enterprise:, embedded: true))

      expect(page).to have_css "a[target=_blank]", count: 2
    end
  end
end
