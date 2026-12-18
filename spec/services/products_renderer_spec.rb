# frozen_string_literal: true

RSpec.describe ProductsRenderer do
  let(:distributor) { create(:distributor_enterprise) }
  let(:order_cycle) { create(:simple_order_cycle, distributors: [distributor]) }
  let(:exchange) { order_cycle.exchanges.to_enterprises(distributor).outgoing.first }
  let(:customer) { create(:customer) }

  describe "sorting and filtering" do
    let(:fruits) { create(:taxon) }
    let(:cakes) { create(:taxon) }
    let(:fruits_supplier) { create(:supplier_enterprise) }
    let(:cakes_supplier) { create(:supplier_enterprise) }
    let!(:product_apples) {
      create(:product, name: "apples", primary_taxon_id: fruits.id,
                       enterprise_id: fruits_supplier.id, inherits_properties: true)
    }
    let!(:product_banana_bread) {
      create(:product, name: "banana bread", primary_taxon_id: cakes.id,
                       enterprise_id: cakes_supplier.id, inherits_properties: true)
    }
    let!(:product_cherries) {
      create(:product, name: "cherries", primary_taxon_id: fruits.id,
                       enterprise_id: fruits_supplier.id, inherits_properties: true)
    }
    let!(:product_doughnuts) {
      create(:product, name: "doughnuts", primary_taxon_id: cakes.id,
                       enterprise_id: cakes_supplier.id, inherits_properties: true)
    }

    before do
      exchange.variants << product_apples.variants.first
      exchange.variants << product_banana_bread.variants.first
      exchange.variants << product_cherries.variants.first
      exchange.variants << product_doughnuts.variants.first
    end

    context "filtering" do
      it "only renders the variants matching the taxon filter" do
        # product_apples has one variant in the fruits taxon; add a second in cakes
        apple_cake = create(:variant, product: product_apples, primary_taxon_id: cakes.id)
        exchange.variants << apple_cake

        products_renderer = described_class.new(
          distributor, order_cycle, customer,
          { q: { "variants_primary_taxon_id_in_any" => [fruits.id] } }
        )

        products = products_renderer.products_view
        expect(products.map(&:id)).to eq([product_apples.id, product_cherries.id])

        apples_variant_ids = products.find { |p| p.id == product_apples.id }.variants.map(&:id)
        expect(apples_variant_ids).to eq([product_apples.variants.first.id])
        expect(apples_variant_ids).not_to include(apple_cake.id)
      end

      it "doesn't return products whose matching variants aren't distributed" do
        # Regression for #15104: product_banana_bread is distributed through its cakes variant.
        # Its fruits variant isn't in the order cycle, so there's nothing to show in fruits.
        create(:variant, product: product_banana_bread, primary_taxon_id: fruits.id)

        products_renderer = described_class.new(
          distributor, order_cycle, customer,
          { q: { "variants_primary_taxon_id_in_any" => [fruits.id] } }
        )

        products = products_renderer.products_view
        expect(products.map(&:id)).to eq([product_apples.id, product_cherries.id])
        expect(products.map { |product| product.variants.count }).to all(be > 0)
        expect(products_renderer.pagination.count).to eq(2)
      end

      it "renders a product with no variant for this shop instead of raising" do
        # Defence in depth for #15104: the taxon filter now keeps such products out, but a
        # product that still comes back without a variant must not raise in the middle of the
        # response, which is what left the shopfront spinner running.
        products_renderer = described_class.new(distributor, order_cycle, customer, {})
        allow(products_renderer).to receive(:variants_for_shop).and_return([])

        products = products_renderer.products_view

        expect(products.map(&:id)).to match_array(
          [product_apples.id, product_banana_bread.id, product_cherries.id, product_doughnuts.id]
        )
        expect(products.map(&:variants)).to all(be_empty)
      end

      it "filters products by name_or_meta_keywords_or_variants_display_as_or_" \
         "variants_display_name_or_variants_enterprise_name_cont" do
        params = [:name, :meta_keywords, :variants_display_as, :variants_display_name,
                  :variants_enterprise_name]
        ransack_param = "#{params.join('_or_')}_cont"
        products_renderer = described_class.new(
          distributor,
          order_cycle,
          customer,
          { q: { "#{ransack_param}": "apples" } }
        )

        product_ids = products_renderer.products_view.map(&:id)
        expect(product_ids).to eq([product_apples.id])
      end

      context "when search filter out all variants of a product" do
        it "returns the product with no variants" do
          # Out of stock variant
          product_cherries.variants.first.update(on_hand: 0, on_demand: false)
          # Variant that will be filtered out
          cherry_cake = create(:variant, product: product_cherries, primary_taxon_id: cakes.id)
          exchange.variants << cherry_cake

          products_renderer = described_class.new(
            distributor, order_cycle, customer,
            { q: { "variants_primary_taxon_id_in_any" => [fruits.id] } }
          )

          products = products_renderer.products_view
          expect(products.map(&:id)).to eq([product_apples.id, product_cherries.id])
          expect(products.last.variants).to be_empty
        end
      end

      context "when property is set" do
        let(:property_organic) { Spree::Property.create! name: 'Organic', presentation: 'Organic' }
        let(:property_conventional) {
          Spree::Property.create! name: 'Conventional', presentation: 'Conventional'
        }

        it "filters products with a product property" do
          product_apples.product_properties.create!({ property_id: property_organic.id,
                                                      value: '1', position: 1 })
          products_renderer = described_class.new(distributor, order_cycle, customer,
                                                  { q: {
                                                    with_properties: [property_organic.id, 999]
                                                  } })

          product_ids = products_renderer.products_view.map(&:id)
          expect(product_ids).to eq([product_apples.id])
        end

        it "filters products with a producer property" do
          fruits_supplier.producer_properties.create!({ property_id: property_organic.id,
                                                        value: '1', position: 1 })

          search_param = { q: { with_properties: [property_organic.id] } }
          products_renderer = described_class.new(distributor, order_cycle, customer, search_param)

          product_ids = products_renderer.products_view.map(&:id)
          expect(product_ids).to eq([product_apples.id, product_cherries.id])
        end

        it "filters products with a property set directly or inherited from a producer" do
          # Regression for #14405: when one producer sets the property at producer level (inherited
          # by its products) and another producer sets the same property directly on a product, the
          # shopfront deduplicates the property into the product bucket and sends only
          # with_properties. Inherited products must still be returned.
          fruits_supplier.producer_properties.create!({ property_id: property_organic.id,
                                                        value: '1', position: 1 })
          product_banana_bread.product_properties.create!({ property_id: property_organic.id,
                                                            value: '1', position: 1 })

          search_param = { q: { with_properties: [property_organic.id] } }
          products_renderer = described_class.new(distributor, order_cycle, customer, search_param)

          product_ids = products_renderer.products_view.map(&:id)
          expect(product_ids).to match_array([product_apples.id, product_cherries.id,
                                              product_banana_bread.id])
        end

        it "filters products with a product property or a producer property" do
          cakes_supplier.producer_properties.create!({ property_id: property_organic.id,
                                                       value: '1', position: 1 })
          product_apples.product_properties.create!({ property_id: property_conventional.id,
                                                      value: '1', position: 1 })

          search_param = { q: { with_properties: [property_organic.id, property_conventional.id] } }
          products_renderer = described_class.new(distributor, order_cycle, customer, search_param)

          product_ids = products_renderer.products_view.map(&:id)
          expect(product_ids).to eq([product_apples.id, product_banana_bread.id,
                                     product_doughnuts.id])
        end

        it "filters product with property and taxon set" do
          stone_fruit = create(:taxon, name: "Stone fruit")
          product_peach =
            create(:product, name: "peach", primary_taxon_id: stone_fruit.id,
                             enterprise_id: fruits_supplier.id, inherits_properties: true)

          fruits_supplier.producer_properties.create!({ property_id: property_organic.id,
                                                        value: '1', position: 1 })
          exchange.variants << product_peach.variants.first

          search_param = { q:
            {
              with_properties: [property_organic.id],
              variants_primary_taxon_id_in_any: [stone_fruit.id],
            } }

          products_renderer = described_class.new(distributor, order_cycle, customer, search_param)

          product_ids = products_renderer.products_view.map(&:id)
          expect(product_ids).to eq([product_peach.id])
        end

        it "filters out products with inherits_properties set to false" do
          product_cherries.update!(inherits_properties: false)
          product_banana_bread.update!(inherits_properties: false)

          fruits_supplier.producer_properties.create!({ property_id: property_organic.id,
                                                        value: '1', position: 1 })

          search_param = { q: { with_properties: [property_organic.id] } }
          products_renderer = described_class.new(distributor, order_cycle, customer, search_param)

          product_ids = products_renderer.products_view.map(&:id)
          expect(product_ids).to eq([product_apples.id])
        end

        it "filters products with property when sorting is enabled" do
          allow(distributor).to receive(:preferred_shopfront_taxon_order) {
            "#{fruits.id},#{cakes.id}"
          }
          product_apples.product_properties.create!({ property_id: property_conventional.id,
                                                      value: '1', position: 1 })
          product_banana_bread.product_properties.create!({ property_id: property_organic.id,
                                                            value: '1', position: 1 })
          product_cherries.product_properties.create!({ property_id: property_organic.id,
                                                        value: '1', position: 1 })
          product_doughnuts.product_properties.create!({ property_id: property_organic.id,
                                                         value: '1', position: 1 })
          products_renderer = described_class.new(distributor, order_cycle, customer,
                                                  { q: {
                                                    with_properties: [property_organic.id]
                                                  } })

          product_ids = products_renderer.products_view.map(&:id)
          expect(product_ids).to eq([product_cherries.id, product_banana_bread.id,
                                     product_doughnuts.id])
        end

        it "filters products with producer properties when sorting is enabled" do
          allow(distributor).to receive(:preferred_shopfront_taxon_order) {
            "#{fruits.id},#{cakes.id}"
          }
          fruits_supplier.producer_properties.create!({ property_id: property_organic.id,
                                                        value: '1', position: 1 })
          search_param = { q: { with_properties: [property_organic.id] } }
          products_renderer = described_class.new(distributor, order_cycle, customer, search_param)

          product_ids = products_renderer.products_view.map(&:id)
          expect(product_ids).to eq([product_apples.id, product_cherries.id])
        end
      end
    end
  end

  context "JSON tests" do
    subject(:products_renderer) { described_class.new(distributor, order_cycle, customer) }

    let(:product) { create(:product) }
    let(:variant) { product.variants.first }

    before do
      exchange.variants << variant
    end

    it "only returns products for the current order cycle" do
      expect(products_renderer.products_json).to include product.name
    end

    it "doesn't return products not in stock" do
      variant.update_attribute(:on_demand, false)
      variant.update_attribute(:on_hand, 0)
      expect(products_renderer.products_json).not_to include product.name
    end

    it "strips html from description" do
      product.update_attribute(:description, "<a href='44'>turtles</a> frogs")
      json = products_renderer.products_json
      expect(json).to include "frogs"
      expect(json).not_to include "<a href"
    end

    it "returns price including fees" do
      # Price is 19.99
      fee = OpenFoodNetwork::EnterpriseFeeCalculator::FeeAmount.new(
        fee_type: :admin, name: "Admin", amount: 978.01
      )
      allow_any_instance_of(OpenFoodNetwork::EnterpriseFeeCalculator).
        to receive(:indexed_fee_breakdown_for).and_return [fee]

      expect(products_renderer.products_json).to include "998.0"
    end

    context "when inventory is enabled", feature: :inventory do
      it "loads tag_list for variants" do
        products_renderer = described_class.new(distributor, order_cycle, customer, {},
                                                inventory_enabled: true)
        VariantOverride.create(variant:, hub: distributor, tag_list: 'lalala')
        expect(products_renderer.products_json).to include "[\"lalala\"]"
      end

      it "loads variant override" do
        products_renderer = described_class.new(distributor, order_cycle, customer, {},
                                                inventory_enabled: true)
        VariantOverride.create(variant:, hub: distributor, price: 25.00)

        json = products_renderer.products_json
        first_variant = JSON.parse(json).first["variants"].first
        expect(first_variant["price_with_fees"]).to eq("25.0")
      end
    end
  end

  describe "#products_view" do
    subject(:products_renderer) { described_class.new(distributor, order_cycle, customer) }

    let(:order_cycle) { create(:simple_order_cycle, distributors: [distributor], variants: [v1]) }
    let(:product) { create(:simple_product) }
    let!(:v1) { create(:variant, product:) }

    it "returns read only product and variants" do
      expect(products_renderer.products_view.first).to be_a(ViewData::Product)
      expect(products_renderer.products_view.first.variants.first).to be_a(ViewData::Variant)
      expect(products_renderer.products_view.first.variants.first.product).to be_a(
        ViewData::SimpleProduct
      )
    end

    it "exposes group_buy on the product and on its variants' simple product" do
      product.update!(group_buy: true)

      view = products_renderer.products_view.first

      expect(view.group_buy).to eq true
      expect(view.variants.first.product.group_buy).to eq true
    end

    it "links products to their pages like the records do" do
      expect(products_renderer.products_view.first.to_param).to eq product.to_param
    end

    it "breaks down the fees of each variant" do
      fee = create(:enterprise_fee, fee_type: "admin", amount: 1.5, name: "Hub admin")
      order_cycle.exchanges.outgoing.first.enterprise_fees << fee

      variant = products_renderer.products_view.first.variants.first

      expect(variant.fees.map(&:to_h)).to eq [
        { fee_type: :admin, name: "Hub admin", amount: 1.5 }
      ]
      expect(variant.price_with_fees).to eq variant.price + 1.5
    end

    context "when product doesn't have any variants" do
      # In exchange, but out of stock
      let(:v1) { create(:variant, product:, on_hand: 0) }

      it "returns an empty array" do
        expect(products_renderer.products_view).to eq([])
      end
    end

    describe "pagination" do
      subject(:products_renderer) {
        described_class.new(distributor, order_cycle, customer, args)
      }

      let(:args) { {} }
      let(:order_cycle) { create(:simple_order_cycle, distributors: [distributor], variants:) }
      let(:product_a) { create(:simple_product, name: "Apples") }
      let(:product_b) { create(:simple_product, name: "Bananas") }
      let(:product_c) { create(:simple_product, name: "Cherries") }
      let(:variants) {
        [product_a, product_b, product_c].map { |product| create(:variant, product:) }
      }

      it "defaults to DEFAULT_PER_PAGE products per page" do
        stub_const("#{described_class}::DEFAULT_PER_PAGE", 2)

        expect(products_renderer.products_view.map(&:name)).to eq(["Apples", "Bananas"])
      end

      it "limits the page to the given per_page" do
        args[:per_page] = 1

        expect(products_renderer.products_view.map(&:name)).to eq(["Apples"])
      end

      it "returns the requested page" do
        args[:per_page] = 1
        args[:page] = 2

        expect(products_renderer.products_view.map(&:name)).to eq(["Bananas"])
      end

      it "returns an empty page when requesting a page beyond the last one" do
        # Regression: #paginate slices the filtered Array directly. With an out-of-range
        # offset, Array#[] returns nil (not []), which used to blow up in #products_view.
        args[:per_page] = 1
        args[:page] = 99

        expect(products_renderer.products_view).to eq([])
      end

      it "describes the pagination of the products" do
        args[:per_page] = 2
        args[:page] = 2

        pagination = products_renderer.pagination
        expect(pagination.count).to eq 3
        expect(pagination.page).to eq 2
        expect(pagination.last).to eq 2
      end

      it "keeps a permitted search in page links" do
        args[:per_page] = 1
        args[:q] = { search_param => "a" }

        url = CGI.unescape(products_renderer.pagination.page_url(:next))
        expect(url).to eq "?q[#{search_param}]=a&page=2&per_page=1"
      end

      def search_param
        "name_or_meta_keywords_or_variants_display_as_or_variants_display_name_or_" \
          "variants_enterprise_name_cont"
      end
    end

    describe "preloading" do
      # Building the view reads `producer` on every variant, which walks source_variants and
      # their enterprise, and `on_hand`/`on_demand`, which read stock items. Each of these
      # tables has to be queried once for the whole page, not once per variant.
      let(:order_cycle) { create(:simple_order_cycle, distributors: [distributor], variants:) }
      let!(:variants) { Array.new(4) { create(:variant, product:) } }

      # Build the fixtures and the renderer up front so their queries aren't counted below.
      before { products_renderer }

      # Every count below is per page or per product. None of them may grow with the number of
      # variants: losing a preload shows up here as spree_variants, enterprises or
      # spree_stock_items climbing with the four variants above.
      it "reads the whole page in a fixed number of queries" do
        expect {
          products_renderer.products_view
        }.to query_database(
          select: {
            spree_products: 1,
            # The variants themselves, eager loaded with their price, enterprise, stock item
            # and linked source variant; plus product.variants.first to inherit properties.
            spree_variants: 2,
            spree_assets: 1,
            spree_product_properties: 1,
            producer_properties: 1,
            enterprises: 1,
            enterprise_fees: 2,
          }
        )
      end
    end

    # Stock is read from preloaded rows so the page doesn't query once per variant, and that
    # shortcut doesn't know about variant overrides. These guard the branch that hands back to
    # the variant when inventory is enabled: drop it and the shop quietly shows the producer's
    # stock instead of the hub's, while the VariantOverride specs still pass.
    describe "on_hand" do
      subject(:variant_view) { products_renderer.products_view.first.variants.first }

      let!(:v1) { create(:variant, product:, on_hand: 3) }

      it "is the producer's stock" do
        expect(variant_view.on_hand).to eq 3
      end

      context "with inventory enabled", feature: :inventory do
        # The controller passes the feature toggle in, see ProductsController#index.
        subject(:products_renderer) {
          described_class.new(distributor, order_cycle, customer, {}, inventory_enabled: true)
        }

        let!(:variant_override) {
          create(:variant_override, hub: distributor, variant: v1, count_on_hand: 7)
        }

        it "is the hub's overridden stock rather than the producer's" do
          expect(variant_view.on_hand).to eq 7
        end
      end
    end

    describe "loading variants" do
      subject(:variant_ids) { products_renderer.products_view.first.variants.map(&:id) }

      let(:order_cycle) {
        create(:simple_order_cycle, distributors: [distributor], variants: [v1, v3, v4])
      }
      let!(:v1) {
        create(:variant, product:, unit_value: 3)
      } # In exchange, not in inventory (ie. not_hidden)
      let!(:v2) { create(:variant, product:, unit_value: 5) } # Not in exchange
      let!(:v3) {
        create(:variant, product:, unit_value: 7,
                         inventory_items: [
                           create(:inventory_item, enterprise: distributor, visible: true)
                         ])
      }
      let!(:v4) {
        create(:variant, product:, unit_value: 9,
                         inventory_items: [
                           create(:inventory_item, enterprise: distributor, visible: false)
                         ])
      }

      it "scopes variants to distribution, ie variant included in the order cycle" do
        expect(variant_ids).to include v1.id
        expect(variant_ids).not_to include v2.id
      end

      context "with inventory enable", feature: :inventory do
        it "does not render variants that have been hidden by the hub" do
          # but does render 'new' variants, ie. v1
          expect(variant_ids).to include v1.id, v3.id
          expect(variant_ids).not_to include v4.id
        end

        context "when distributor opts to only see variants in its inventory" do
          before do
            allow(distributor).to receive(:prefers_product_selection_from_inventory_only?) { true }
          end

          it "doesn't render variants that haven't been explicitly added to inventory" do
            # but does render 'new' variants, ie. v1
            expect(variant_ids).to include v3.id
            expect(variant_ids).not_to include v1.id, v4.id
          end
        end
      end
    end
  end

  describe "#properties" do
    let(:products_renderer) { described_class.new(distributor, order_cycle, customer, args) }
    let(:args) { {} }
    let(:apples_supplier) { create(:supplier_enterprise) }
    let(:bananas_supplier) { create(:supplier_enterprise) }
    let!(:product_apples) {
      create(:product, name: "apples", enterprise_id: apples_supplier.id,
                       inherits_properties: true)
    }
    let!(:product_bananas) {
      create(:product, name: "bananas", enterprise_id: bananas_supplier.id,
                       inherits_properties: true)
    }

    let(:shared)      { Spree::Property.create!(name: "shared", presentation: "shared") }
    let(:aromatic)    { Spree::Property.create!(name: "aromatic", presentation: "aromatic") }
    let(:bountiful)   { Spree::Property.create!(name: "bountiful", presentation: "bountiful") }
    let(:organic)     { Spree::Property.create!(name: "organic", presentation: "organic") }
    let(:biodynamic)  { Spree::Property.create!(name: "biodynamic", presentation: "biodynamic") }
    let(:unrelated)   { Spree::Property.create!(name: "unrelated", presentation: "unrelated") }
    subject { products_renderer.properties }

    before do
      exchange.variants << product_apples.variants.first
      exchange.variants << product_bananas.variants.first
    end

    def add_product_properties(product, *properties)
      properties.each { |property| product.product_properties.create! property: }
    end

    def add_producer_properties(enterprise, *properties)
      properties.each { |property| enterprise.producer_properties.create! property: }
    end

    it "provides all product properties" do
      add_product_properties(product_apples, shared, aromatic)
      add_product_properties(product_bananas, shared, bountiful)

      expect(subject).to match_array [shared, aromatic, bountiful]
    end

    it "provides all producer properties" do
      add_producer_properties(apples_supplier, shared, organic)
      add_producer_properties(bananas_supplier, shared, biodynamic)

      expect(subject).to match_array [shared, organic, biodynamic]
    end

    it "provides all product and producer properties, alphabetically" do
      add_product_properties(product_apples, shared, aromatic)
      add_product_properties(product_bananas, shared, bountiful)
      add_producer_properties(apples_supplier, shared, organic)
      add_producer_properties(bananas_supplier, shared, biodynamic)

      expect{ subject }.to query_database 45

      expect(subject).to eq [
        aromatic, biodynamic, bountiful, organic, shared
      ]
    end

    it "provides only distributed producer properties for a subsequent variant" do
      # Product has a second variant, from other enterprise. Only second variant is in order cycle.
      other_property = Spree::Property.create!(name: "other", presentation: "other")
      other_enterprise = create(:supplier_enterprise)
      other_variant = create(:variant, product: product_apples, enterprise: other_enterprise)
      exchange.variants = [other_variant]

      add_producer_properties(apples_supplier, shared, organic)
      add_producer_properties(other_enterprise, shared, other_property)

      expect(subject).to match_array [other_property, shared]
    end

    it "provides no properties when none are set" do
      expect(subject).to match_array []
    end

    context "with products that aren't distributed" do
      let(:other_supplier) { create(:supplier_enterprise) }
      let!(:product_other) {
        create(:product, name: "other", enterprise_id: other_supplier.id,
                         inherits_properties: true)
      }

      before do
        add_product_properties(product_apples, aromatic)
        add_product_properties(product_other, unrelated)
        add_producer_properties(other_supplier, biodynamic)
      end

      it "excludes properties of products that aren't in the order cycle" do
        expect(subject).to eq [aromatic]
      end

      it "excludes properties of products that are out of stock" do
        variant = product_other.variants.first
        variant.update!(on_demand: false, on_hand: 0)
        exchange.variants << variant

        expect(subject).to eq [aromatic]
      end
    end

    # If all of the producer's products in the order cycle don't inherit properties,
    # then the producer's properties shouldn't show here.
    context "when a product doesn't inherit properties" do
      before do
        product_bananas.update!(inherits_properties: false)
      end

      it "excludes its producer properties" do
        add_producer_properties(apples_supplier, organic)
        add_producer_properties(bananas_supplier, biodynamic)
        add_product_properties(product_bananas, bountiful)

        expect(subject).to include organic
        expect(subject).not_to include biodynamic
        expect(subject).to include bountiful # still includes product properties though
      end
    end

    context "when filtering args are given" do
      let(:all_properties) { [aromatic, bountiful, organic, biodynamic] }

      before do
        add_product_properties(product_apples, aromatic)
        add_product_properties(product_bananas, bountiful)
        add_producer_properties(apples_supplier, organic)
        add_producer_properties(bananas_supplier, biodynamic)
      end

      it "ignores a product property filter" do
        args[:q] = { with_properties: [aromatic.id] }

        expect(products_renderer.products_view.count).to eq 1
        expect(subject).to match_array all_properties
      end

      it "ignores pagination" do
        args[:per_page] = "1"

        expect(products_renderer.products_view.count).to eq 1
        expect(subject).to match_array all_properties
      end

      it "is narrowed down by a search parameter" do
        args[:q] = { name_cont: "apples" }

        expect(products_renderer.products_view.count).to eq 1
        pending; expect(subject).to match_array [aromatic, organic]
      end

      it "is narrowed down by a category parameter" do
        pending
        # args[:q] = { name_cont: "apples" }

        expect(products_renderer.products_view.count).to eq 1
        expect(subject).to match_array [aromatic, organic]
      end
    end
  end
end
