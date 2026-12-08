# frozen_string_literal: true

RSpec.describe "Shop" do
  include_context "session helper"
  include FileHelper

  let(:pm) { create(:payment_method) }
  let(:sm) { create(:shipping_method) }
  let(:distributor) {
    create(:distributor_enterprise, payment_methods: [pm], shipping_methods: [sm])
  }
  let(:order_cycle) { create(:simple_order_cycle, distributors: [distributor]) }
  let(:order) { create(:order, distributor:, order_cycle:) }

  describe "GET /shop/changeable_orders_alert" do
    let(:user) { create(:user) }

    before do
      session_hash[:order_id] = order.id
      sign_in user
    end

    it "is empty without orders to change, even with annotated views" do
      allow(ActionView::Base).to receive(:annotate_rendered_view_with_filenames).and_return(true)

      get "/shop/changeable_orders_alert"

      expect(response).to have_http_status(:ok)
      expect(response.body).to eq ""
    end

    it "links to an order the shopper can still change" do
      distributor.update!(allow_order_changes: true)
      completed = create(:completed_order_with_totals, distributor:, order_cycle:, user:)

      get "/shop/changeable_orders_alert"

      expect(response.body).to include "is open for review"
      expect(response.body).to include "href='/orders/#{completed.number}'"
    end
  end

  describe "GET /shop/product_modal" do
    before do
      session_hash[:order_id] = order.id
    end

    context "when the product is distributed by the current shop" do
      it "renders modal HTML with product details and Stimulus attributes" do
        product = create(:simple_product, description: "<p>Fresh apples</p>")
        product.properties << create(:property, name: "Organic")
        order_cycle.exchanges.outgoing.first.variants << product.variants.first

        get "/shop/product_modal", params: {
          product_id: product.id,
          order_cycle_id: order_cycle.id
        }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include(product.name)
        expect(response.body).to include(product.variants.first.enterprise.name)
        expect(response.body).to include(
          "data-controller=\"modal shop-product-modal\""
        )
        expect(response.body).to include("data-modal-instant-value")
        expect(response.body).to include(
          "id=\"shop-product-modal-#{product.id}\""
        )
        expect(response.body).to include("<p>Fresh apples</p>")
        expect(response.body).to include("cap color")
        expect(response.body).to include("ofn-thumbnail-carousel")
      end
    end

    context "when a variant is not available for purchase" do
      # Reproduces #14718: a carousel must not show images of variants a customer can't buy.
      it "shows images of available variants but not of unavailable ones" do
        product = create(:simple_product)
        available_variant = product.variants.first
        available_variant.update!(on_demand: true)
        unavailable_variant = create(:variant, product:, on_demand: false)
        unavailable_variant.stock_items.update_all(count_on_hand: 0)

        order_cycle.exchanges.outgoing.first.variants << [available_variant, unavailable_variant]

        available_image = Spree::Image.create!(
          attachment: white_logo_file, viewable: available_variant
        )
        unavailable_image = Spree::Image.create!(
          attachment: white_logo_file, viewable: unavailable_variant
        )

        get "/shop/product_modal", params: {
          product_id: product.id,
          order_cycle_id: order_cycle.id
        }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include(available_image.url(:large))
        expect(response.body).not_to include(unavailable_image.url(:large))
      end
    end

    context "when the product is not distributed by the current shop" do
      it "returns not found" do
        product = create(:simple_product)

        get "/shop/product_modal", params: {
          product_id: product.id,
          order_cycle_id: order_cycle.id
        }

        expect(response).to have_http_status(:not_found)
        expect(response.body).to be_empty
      end
    end

    context "when no open order cycle exists" do
      it "returns not found" do
        product = create(:simple_product)
        order_cycle.update!(
          orders_open_at: 1.week.ago, orders_close_at: 1.day.ago
        )

        get "/shop/product_modal", params: {
          product_id: product.id,
          order_cycle_id: order_cycle.id
        }

        expect(response).to have_http_status(:not_found)
        expect(response.body).to be_empty
      end
    end
  end
end
