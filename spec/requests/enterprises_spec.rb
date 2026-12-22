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
  end
end
