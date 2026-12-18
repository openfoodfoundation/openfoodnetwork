# frozen_string_literal: true

RSpec.describe EnterprisesController do
  describe "GET /enterprises/:permalink" do
    # `resources :enterprises` used to generate a `show` route which matched
    # first and raised, because the controller has no `show` action.
    it "redirects legacy enterprise URLs to the home page" do
      get "/enterprises/some-old-permalink"

      expect(response).to redirect_to("/")
    end
  end

  describe "GET /enterprises/:id/overlay" do
    let(:page) { Capybara::Node::Simple.new(response.body) }
    let(:producer) {
      create(:supplier_enterprise, name: "Fred's Farm", long_description: "<p>Fine veg</p>")
    }

    it "tells about the enterprise, without the page layout" do
      get overlay_enterprise_path(producer.id)

      expect(response).to have_http_status :ok
      expect(response.body).not_to include "<html"
      expect(page).to have_css "[role=dialog] h3", text: "Fred's Farm"
      expect(page).to have_content "Fine veg"
    end

    it "doesn't tell about hidden enterprises" do
      producer.update!(visible: "hidden")

      get overlay_enterprise_path(producer.id)

      expect(response).to have_http_status :not_found
    end

    it "doesn't find unknown enterprises" do
      get "/enterprises/no-such-enterprise/overlay"

      expect(response).to have_http_status :not_found
    end

    it "opens shops in a new tab within an embedded shopfront" do
      hub = create(:distributor_enterprise)

      get overlay_enterprise_path(hub.id, embedded_shopfront: true)

      expect(page).to have_link hub.name, href: "/#{hub.permalink}/shop#/shop_panel"
      expect(page).to have_css "a[target=_blank]", text: hub.name
    end

    describe "links to shops" do
      let(:shop) { create(:distributor_enterprise, with_payment_and_shipping: true) }
      let(:other_shop) { create(:distributor_enterprise, name: "Other Shop") }
      let(:product) { create(:product, enterprise_id: producer.id) }
      let!(:order_cycle) {
        create(:simple_order_cycle, distributors: [shop], coordinator: shop,
                                    variants: [product.variants.first])
      }

      before do
        # Starts a cart at the shop.
        post "/#{shop.permalink}/products/#{product.id}/order_cycle",
             params: { order_cycle_id: order_cycle.id }
      end

      it "go there directly while the cart is empty" do
        get overlay_enterprise_path(other_shop.id)

        expect(page).to have_content "Change shop to"
        expect(page).not_to have_css "a[data-confirm]"
      end

      it "ask before emptying the cart at another shop" do
        Spree::Order.last.contents.add(product.variants.first)

        get overlay_enterprise_path(other_shop.id)

        # The name and the shop link
        expect(page).to have_css "a[data-confirm]", count: 2
        expect(page).to have_css "a[data-confirm]", text: "Other Shop (Closed)"
        expect(page.find("a[data-confirm]", match: :first)["data-confirm"]).to eq(
          "Are you sure? This will change your selected hub and remove any items in your " \
          "shopping cart."
        )
      end

      it "don't ask about the shop of the cart" do
        Spree::Order.last.contents.add(product.variants.first)

        get overlay_enterprise_path(shop.id)

        expect(page).to have_content "Shop now at"
        expect(page).not_to have_css "a[data-confirm]"
      end
    end
  end
end
