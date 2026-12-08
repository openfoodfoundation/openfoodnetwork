# frozen_string_literal: true

RSpec.describe "Shopfront menu" do
  describe "cart sidebar" do
    it "renders the server-rendered cart" do
      get shops_path

      expect(response.body).to include('id="cart-sidebar"')
      expect(response.body).to include('data-controller="cart-sidebar"')
    end
  end
end
