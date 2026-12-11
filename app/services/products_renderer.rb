# frozen_string_literal: true

require 'open_food_network/scope_product_to_hub'

class ProductsRenderer
  include Pagy::Method

  class NoProducts < RuntimeError; end
  DEFAULT_PER_PAGE = 10
  TAXON_FILTER = "variants_primary_taxon_id_in_any"

  def initialize(distributor, order_cycle, customer, args = {}, **options)
    @distributor = distributor
    @order_cycle = order_cycle
    @customer = customer
    @args = args
    @options = options
  end

  def products_json
    raise NoProducts unless order_cycle && distributor && products

    ActiveModel::ArraySerializer.new(products,
                                     each_serializer: Api::ProductSerializer,
                                     current_order_cycle: order_cycle,
                                     current_distributor: distributor,
                                     variants: variants_for_shop_by_id,
                                     enterprise_fee_calculator:).to_json
  end

  # The Pagy object for the current page of products, e.g. to render page links
  def pagination
    products
    @pagination
  end

  # Generate read only data, with variants filtered for shop
  def products_view
    @products_view ||= products.map do |product|
      attrs = product.slice(*ViewData::Product.members)
      attrs[:variants] = variants_view(product)
      ViewData::Product.new(**attrs)
    end
  end

  # List all properties attached to these products (whether directly or by enterprise).
  # This is intended to replace the dual lists used in the Angular JS.
  def properties
    distributed_products.properties_relation.order(:presentation)
  end

  private

  attr_reader :order_cycle, :distributor, :customer, :args, :options

  def variants_view(product)
    simple_product = ViewData::SimpleProduct.new(**product.slice(*ViewData::SimpleProduct.members))

    # A product with no variant for this shop would otherwise raise here before the response
    # is finished, which leaves the shopfront spinner running (see #15104).
    variants_for_shop_by_id.fetch(product.id, []).map do |variant|
      presenter = VariantPresenter.new(
        variant:, distributor:, order_cycle:, enterprise_fee_calculator:
      )

      ViewData::Variant.new(
        **variant.slice(:id, :on_demand, :display_name, :name_to_display,
                        :unit_to_display, :price, :enterprise, :producer),
        on_hand: on_hand(variant),
        price_with_fees: presenter.price_with_fees,
        display_price_with_fees: presenter.display_price_with_fees,
        unit_price: presenter.unit_price,
        display_unit_price: presenter.display_unit_price,
        fees: presenter.fee_breakdown,
        product: simple_product
      )
    end
  end

  # Spree::Variant#on_hand sums stock in the database on every call, because stock is live and
  # the caller may have just changed it. Rendering the shop doesn't write stock, so use the
  # loaded data instead of querying once per variant.
  #
  # Variant overrides replace the producer's stock entirely, so leave those to the variant.
  def on_hand(variant)
    return variant.on_hand if inventory_enabled?

    variant.loaded_on_hand
  end

  def products
    return unless order_cycle

    @products ||= begin
      results = filter(distributed_products.products_relation)

      paginated_products = paginate(results)

      if inventory_enabled?
        # Scope results with variant_overrides
        paginated_products.each { |product| product_scoper.scope(product) }
      end

      paginated_products
    end
  end

  def product_scoper
    @product_scoper ||= OpenFoodNetwork::ScopeProductToHub.new(distributor)
  end

  def enterprise_fee_calculator
    @enterprise_fee_calculator ||= OpenFoodNetwork::EnterpriseFeeCalculator.new(
      distributor, order_cycle
    )
  end

  def filter(query)
    # Ransack would match the taxon against all variants of a product, including the ones that
    # aren't distributed. Match it against the distributed variants instead, the same ones that
    # are rendered, so that a returned product always has a variant to show.
    if taxon_ids.present?
      distributed_variant_products = distributed_products.variants_relation.
        where(primary_taxon_id: taxon_ids).
        reselect(:product_id)

      query = query.where(id: distributed_variant_products)
    end

    query.ransack(args[:q]&.except(TAXON_FILTER)).result.to_a
  end

  def taxon_ids
    args[:q]&.dig(TAXON_FILTER)
  end

  def paginate(results)
    @pagination, paginated_results = pagy(
      :offset,
      results,
      page: args[:page] || 1,
      limit: args[:per_page] || DEFAULT_PER_PAGE,
      # Passing in only necessary params for pagy links.
      # per_page is always set by controller and so doesn't need to be included in links.
      request: { params: args.slice(:q) }
    )

    paginated_results
  end

  def distributed_products
    @distributed_products ||= OrderCycles::DistributedProductsService.new(distributor, order_cycle,
                                                                          customer, **options)
  end

  def variants_for_shop
    @variants_for_shop ||= begin
      variants = distributed_products.variants_relation.
        includes(:default_price, :product, :enterprise, :stock_items, :image,
                 source_variants: :enterprise).
        where(product_id: products)

      # Products are filtered by the taxons of their distributed variants (see #filter). Apply the
      # same filter to the variants so that only the variants in the requested categories are
      # rendered.
      variants = variants.where(primary_taxon_id: taxon_ids) if taxon_ids.present?

      if inventory_enabled?
        # Scope results with variant_overrides
        scoper = OpenFoodNetwork::ScopeVariantToHub.new(distributor)
        variants = variants.each { |v| scoper.scope(v) }
      end

      variants
    end
  end

  def variants_for_shop_by_id
    index_by_product_id variants_for_shop
  end

  def index_by_product_id(variants)
    variants.each_with_object({}) do |v, vs|
      vs[v.product_id] ||= []
      vs[v.product_id] << v
    end
  end

  def inventory_enabled?
    options[:inventory_enabled] && !options[:variant_tag_enabled]
  end
end
