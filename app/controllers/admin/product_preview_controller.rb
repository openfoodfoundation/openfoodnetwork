# frozen_string_literal: true

module Admin
  class ProductPreviewController < Spree::Admin::BaseController
    helper Admin::ProductsHelper

    def show
      @product = Spree::Product.find(params[:id])
      authorize! :show, @product

      @grid_view = grid_view?
      # The product details show the product's page instead of the product modal.
      @product_pages = product_pages?
      if @grid_view || @product_pages
        @product_view = ProductPreviewRenderer.new(@product).product_view
      end

      respond_with do |format|
        format.turbo_stream {
          render "admin/products_v3/product_preview", status: :ok
        }
      end
    end

    private

    def model_class
      Spree::Product
    end

    # Shops can display their products as a grid, so the people running those shops preview
    # the product as a tile of it.
    def grid_view?
      spree_current_user.enterprises.is_distributor.any?(&:shopfront_grid_view?)
    end

    # Shops with product pages show products on a page instead of in a modal, so the people
    # running those shops preview that page, whichever producer the product is from.
    def product_pages?
      OpenFoodNetwork::FeatureToggle.enabled?(
        "product-pages", spree_current_user, *spree_current_user.enterprises.is_distributor
      )
    end
  end
end
