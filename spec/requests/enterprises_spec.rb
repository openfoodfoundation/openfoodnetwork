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

  describe "GET /:permalink/shop" do
    let(:distributor) {
      create(
        :distributor_enterprise,
        with_payment_and_shipping: true,
        name: "Tout Ô'pré",
      )
    }
    let(:page) { response.parsed_body }

    def og_content(property)
      page.at_css("meta[property='og:#{property}']")["content"]
    end

    it "escapes the OpenGraph title only once" do
      get enterprise_shop_path(distributor)

      expect(response).to have_http_status(:ok)
      expect(og_content("title")).to eq "Tout Ô'pré"
    end

    it "keeps markup in the shop name escaped" do
      name = '"><script id="injected">alert(1)</script>'
      distributor.update_column(:name, name)

      get enterprise_shop_path(distributor)

      expect(og_content("title")).to eq name
      expect(page.at_css("script#injected")).to be_nil
    end
  end
end
