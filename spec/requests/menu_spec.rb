# frozen_string_literal: true

RSpec.describe "Shopfront menu" do
  describe "cart sidebar" do
    it "renders the AngularJS cart when the current shop displays a list" do
      get shops_path

      expect(response.body).to include("CartDropdownCtrl")
      expect(response.body).not_to include('id="cart-sidebar"')
    end

    context "when the current shop displays products as a grid" do
      let(:distributor) {
        create(:distributor_enterprise, preferred_shopfront_product_display: "grid")
      }

      before do
        allow_any_instance_of(EnterprisesHelper)
          .to receive(:current_distributor).and_return(distributor)
      end

      it "renders the server-rendered cart" do
        get shops_path

        expect(response.body).to include('id="cart-sidebar"')
        expect(response.body).to include('data-controller="cart-sidebar"')
        expect(response.body).not_to include("CartDropdownCtrl")
      end
    end
  end
end
