# frozen_string_literal: true

require 'system_helper'

RSpec.describe "As a consumer I want to view products" do
  include AuthenticationHelper
  include WebHelper
  include ShopWorkflow
  include UIComponentHelper

  describe "on their own pages" do
    let(:enterprise) {
      create(:distributor_enterprise, name: "The Garlic Guru", with_payment_and_shipping: true)
    }
    let(:producer) { create(:supplier_enterprise, name: "Onion Orchard") }
    let(:product) { create(:product, enterprise_id: enterprise.id, name: "Garlic") }
    let!(:big_bag) {
      create(:variant, product:, enterprise:, display_name: "Big bag", unit_value: 2000)
    }
    let!(:other_farm_bag) {
      create(:variant, product:, enterprise: producer, display_name: "Neighbour's bag")
    }
    let!(:order_cycle) {
      create(
        :simple_order_cycle,
        distributors: [enterprise], coordinator: enterprise,
        variants: product.variants,
        orders_close_at: 2.days.from_now
      )
    }

    it "lists all variants of the product" do
      visit enterprise_product_path(enterprise, product)

      expect(page).to have_content "Garlic"
      expect(page).to have_selector ".variant-list li", count: 3
      expect(page).to have_selector ".variant-name", text: "Big bag"
      expect(page).to have_selector ".variant-unit", text: "2kg"

      # Variants of several producers name their producer, the shared header doesn't.
      expect(page).to have_selector ".variant-producer", text: "from Onion Orchard"
      expect(page).not_to have_selector ".product-producer"
    end

    it "explains the price and the unit price" do
      fee = create(:enterprise_fee, fee_type: "admin", amount: 1.5, name: "Hub admin")
      order_cycle.exchanges.outgoing.first.enterprise_fees << fee

      visit enterprise_product_path(enterprise, product)

      within ".variant-list li", text: "Big bag" do
        click_button "Price breakdown"
      end
      expect(page).to have_content "Hub admin $1.50"

      find("body").send_keys(:escape)
      expect(page).not_to have_content "Hub admin"

      within ".variant-list li", text: "Big bag" do
        click_button "About the unit price"
      end
      expect(page).to have_content "This is the unit price of this product."
    end

    # smoke test
    it "and add a variant to the cart" do
      visit enterprise_product_path(enterprise, product)

      expect(page).to have_content "Garlic"

      click_button "Add Garlic - Big bag - 2kg to cart"
      expect(page).to have_field "Quantity of Garlic - Big bag - 2kg", with: "1"
      expect(page).to have_content "1 in cart"

      click_button "Increase quantity of Garlic - Big bag - 2kg"
      expect(page).to have_field "Quantity of Garlic - Big bag - 2kg", with: "2"
      expect(page).to have_content "2 in cart"

      # The cart is saved for this shop, not just displayed.
      expect(page).to have_selector ".cart-span", text: "2"
      expect(Spree::LineItem.where(variant: big_bag).sum(:quantity)).to eq 2
    end

    context "when the shopper is already shopping at another shop" do
      let(:other_shop) {
        create(:distributor_enterprise, name: "The Onion Outlet",
                                        with_payment_and_shipping: true)
      }
      let(:other_product) { create(:product, enterprise_id: other_shop.id, name: "Onions") }
      let!(:other_order_cycle) {
        create(:simple_order_cycle, distributors: [other_shop], coordinator: other_shop,
                                    variants: other_product.variants)
      }

      it "leaves their cart alone" do
        visit enterprise_product_path(other_shop, other_product)
        within ".variant-list li", text: "1g" do
          click_button "Add"
          expect(page).to have_content "1 in cart"
        end
        expect(page).to have_selector ".cart-span", text: "1"

        visit enterprise_product_path(enterprise, product)

        expect(page).to have_selector ".variant-list"
        expect(page).to have_selector ".cart-span", text: "1"
        expect(Spree::Order.last).to have_attributes(
          distributor: other_shop, order_cycle: other_order_cycle
        )
      end
    end

    context "with several order cycles to choose from" do
      let!(:later_order_cycle) {
        create(
          :simple_order_cycle,
          distributors: [enterprise], coordinator: enterprise,
          variants: [big_bag],
          orders_close_at: 4.days.from_now
        )
      }

      before do
        order_cycle.exchanges.to_enterprises(enterprise).outgoing.first
          .update!(pickup_time: "this week")
        later_order_cycle.exchanges.to_enterprises(enterprise).outgoing.first
          .update!(pickup_time: "next week")
      end

      it "lists the variants of the order cycle the shopper chooses" do
        visit enterprise_product_path(enterprise, product)

        expect(page).to have_content "Please choose when you want your order"
        expect(page).not_to have_selector ".variant-list"

        select "next week", from: "order_cycle_id"

        expect(page).to have_content "Next order closing in 4 days"
        expect(page).to have_selector ".variant-list li", count: 1
        expect(page).to have_selector ".variant-name", text: "Big bag"

        # The choice belongs to the cart, so the shopper can go on to fill it.
        expect(Spree::Order.last.distributor).to eq enterprise
        expect(Spree::Order.last.order_cycle).to eq later_order_cycle
      end

      it "asks before emptying the cart to change order cycle" do
        visit enterprise_product_path(enterprise, product)
        select "this week", from: "order_cycle_id"

        within ".variant-list li", text: "Big bag" do
          click_button "Add"
          expect(page).to have_content "1 in cart"
        end
        expect(page).to have_selector ".cart-span", text: "1"

        handle_js_confirm(false) do
          select "next week", from: "order_cycle_id"

          expect(page).to have_select "order_cycle_id", selected: "this week"
          expect(Spree::Order.last.order_cycle).to eq order_cycle
          expect(Spree::Order.last.line_items).to be_present
        end

        handle_js_confirm(true) do
          select "next week", from: "order_cycle_id"

          expect(page).to have_content "Next order closing in 4 days"
          expect(Spree::Order.last.order_cycle).to eq later_order_cycle
          expect(Spree::Order.last.line_items).to be_empty
        end
      end
    end

    describe "the overlay about a producer" do
      before do
        producer.update!(long_description: "<p>Onions since 1901</p>")
      end

      it "opens from the producer's name and closes again" do
        visit enterprise_product_path(enterprise, product)

        within ".variant-list li", text: "Neighbour's bag" do
          click_button "About Onion Orchard"
        end
        within "[role=dialog]", text: "Onion Orchard" do
          expect(page).to have_content "Onions since 1901"
          click_button "Close"
        end
        expect(page).not_to have_content "Onions since 1901"

        click_button "About Onion Orchard"
        expect(page).to have_content "Onions since 1901"
        page.driver.browser.keyboard.type(:escape)
        expect(page).not_to have_content "Onions since 1901"

        click_button "About Onion Orchard"
        expect(page).to have_content "Onions since 1901"
        find(".reveal-modal-bg").click(x: 10, y: 10)
        expect(page).not_to have_content "Onions since 1901"

        # Each producer has their own.
        within ".variant-list li", text: "Big bag" do
          click_button "About The Garlic Guru"
        end
        expect(page).to have_selector "[role=dialog] h3", text: "The Garlic Guru"
      end

      it "names a hidden producer only" do
        producer.update!(visible: "hidden")

        visit enterprise_product_path(enterprise, product)

        expect(page).to have_selector ".variant-producer", text: "from Onion Orchard"
        expect(page).not_to have_button "About Onion Orchard"
      end

      describe "changing shop" do
        let!(:other_shop) {
          create(:distributor_enterprise, name: "The Onion Outlet", with_payment_and_shipping: true)
        }

        before do
          create(:enterprise_relationship, parent: producer, child: other_shop)
          create(:simple_order_cycle, distributors: [other_shop], coordinator: other_shop)
        end

        def add_big_bag_to_cart
          within ".variant-list li", text: "Big bag" do
            click_button "Add"
            expect(page).to have_content "1 in cart"
          end
          expect(page).to have_selector ".cart-span", text: "1"
        end

        # An unexpected confirmation would fail these specs.
        it "goes to another shop while the cart is empty" do
          visit enterprise_product_path(enterprise, product)

          click_button "About Onion Orchard"
          within("[role=dialog]") { click_link "The Onion Outlet (Open)" }

          expect(page).to have_current_path enterprise_shop_path(other_shop)
        end

        it "asks before emptying the cart" do
          visit enterprise_product_path(enterprise, product)
          add_big_bag_to_cart

          click_button "About Onion Orchard"
          within "[role=dialog]" do
            expect(page).to have_content "Shop for Onion Orchard products at"

            dismiss_confirm "This will change your selected hub" do
              click_link "The Onion Outlet (Open)"
            end
          end
          expect(page).to have_current_path enterprise_product_path(enterprise, product)

          within "[role=dialog]" do
            accept_confirm "This will change your selected hub" do
              click_link "The Onion Outlet (Open)"
            end
          end
          expect(page).to have_current_path enterprise_shop_path(other_shop)
          expect(Spree::Order.last.distributor).to eq other_shop
          expect(Spree::Order.last.line_items).to be_empty
        end

        it "goes back to the cart's shop without asking" do
          visit enterprise_product_path(enterprise, product)
          add_big_bag_to_cart

          within(".variant-list li", text: "Big bag") { click_button "About The Garlic Guru" }
          within "[role=dialog]" do
            expect(page).to have_content "Shop now at"
            click_link "The Garlic Guru (Open)"
          end

          expect(page).to have_current_path enterprise_shop_path(enterprise)
          expect(Spree::Order.last.line_items.count).to eq 1
        end
      end
    end

    context "when the shop has no open order cycle" do
      before { order_cycle.update!(orders_close_at: 1.day.ago) }

      it "says that the product is unavailable" do
        visit enterprise_product_path(enterprise, product)

        expect(page).to have_content "Product unavailable"
        expect(page).not_to have_selector ".variant-list"
      end
    end
  end

  describe "from the shop's product list", feature: "product-pages" do
    let(:enterprise) {
      create(:distributor_enterprise, name: "The Garlic Guru", with_payment_and_shipping: true)
    }
    let(:products) {
      Array.new(12) { |i|
        create(:product, enterprise_id: enterprise.id, name: format("Garlic %02d", i + 1))
      }
    }
    let(:product) { products[8] }
    let(:variant) { product.variants.first }
    let!(:order_cycle) {
      create(:simple_order_cycle, distributors: [enterprise], coordinator: enterprise,
                                  variants: products.map(&:variants).flatten)
    }

    it "shows the product's page over the list and goes back to the same place" do
      visit enterprise_shop_path(enterprise)
      link = find("#product-#{product.id} h3 a")
      page.execute_script(<<~JS)
        window.listStillInMemory = true;
        document.addEventListener("click", () => { window.listPosition = scrollY }, true);
      JS

      link.click

      within "dialog.product-page-overlay" do
        expect(page).to have_selector ".product-page-header", text: "Garlic 09"
        expect(page).to have_selector ".variant-list li", count: 1
      end
      expect(page).to have_current_path enterprise_product_path(enterprise, product)
      expect(page).to have_title "Garlic 09 from The Garlic Guru - Open Food Network"

      # The page shows the shop's tabs like the product page. The list's tab goes back to it.
      within("dialog.product-page-overlay") { click_link "Shop" }

      expect(page).not_to have_selector "dialog.product-page-overlay[open]"
      expect(page).to have_current_path enterprise_shop_path(enterprise), ignore_query: true
      expect(page.evaluate_script("window.listStillInMemory")).to be true
      list_position = page.evaluate_script("window.listPosition")
      expect(list_position).to be > 0
      expect(page.evaluate_script("window.scrollY")).to eq list_position

      # The browser's buttons go back and forth too.
      link.click
      expect(page).to have_selector ".product-page-header", text: "Garlic 09"
      page.go_back
      expect(page).not_to have_selector "dialog.product-page-overlay[open]"
      page.go_forward
      expect(page).to have_selector ".product-page-header", text: "Garlic 09"
      expect(page).to have_current_path enterprise_product_path(enterprise, product)
    end

    it "closes a price breakdown with Escape before the product's page" do
      visit enterprise_shop_path(enterprise)
      find("#product-#{product.id} h3 a").click

      within "dialog.product-page-overlay" do
        first(".price .info-popover-button").click
        expect(page).to have_selector ".info-popover-content", visible: true
      end

      page.driver.browser.keyboard.type(:escape)
      expect(page).not_to have_selector ".info-popover-content", visible: true
      expect(page).to have_selector "dialog.product-page-overlay[open]"
      expect(page).to have_current_path enterprise_product_path(enterprise, product)

      page.driver.browser.keyboard.type(:escape)
      expect(page).not_to have_selector "dialog.product-page-overlay[open]"
      expect(page).to have_current_path enterprise_shop_path(enterprise), ignore_query: true
    end

    it "tells about the producer over the product's page" do
      enterprise.update!(long_description: "<p>Garlic since 1901</p>")
      visit enterprise_shop_path(enterprise)
      find("#product-#{product.id} h3 a").click

      within("dialog.product-page-overlay") { click_button "About The Garlic Guru" }
      expect(page).to have_content "Garlic since 1901"

      # Escape closes the overlay about the producer before the product's page.
      page.driver.browser.keyboard.type(:escape)
      expect(page).not_to have_content "Garlic since 1901"
      expect(page).to have_selector "dialog.product-page-overlay[open]"

      page.driver.browser.keyboard.type(:escape)
      expect(page).not_to have_selector "dialog.product-page-overlay[open]"
    end

    it "tells about the producer over the list" do
      farm = create(:supplier_enterprise, name: "Garlic Farm",
                                          long_description: "<p>Garlic since 1901</p>")
      variant.update!(enterprise: farm)
      order_cycle.exchanges.create!(sender: farm, receiver: enterprise, incoming: true)
      visit enterprise_shop_path(enterprise)

      within("#product-#{product.id}") { click_button "About Garlic Farm" }

      within ".enterprise-overlay" do
        expect(page).to have_content "Garlic since 1901"
        click_button "Close"
      end
      expect(page).not_to have_content "Garlic since 1901"
    end

    it "shows the shop's other tabs from the product's page" do
      visit enterprise_shop_path(enterprise)
      find("#product-#{product.id} h3 a").click
      expect(page).to have_selector "dialog.product-page-overlay[open]"

      within("dialog.product-page-overlay") { click_link "About" }

      expect(page).not_to have_selector "dialog.product-page-overlay[open]"
      expect(page).to have_current_path enterprise_shop_path(enterprise), ignore_query: true
      expect(page).to have_selector "#shop-tabs a.selected", text: "About"
      expect(page.evaluate_script("window.scrollY")).to eq 0
    end

    it "keeps the product's page in view with the phone menu open" do
      page.driver.resize(400, 850)
      visit enterprise_shop_path(enterprise)
      find("#product-#{product.id} h3 a").click
      expect(page).to have_selector "dialog.product-page-overlay[open]"
      page.execute_script("document.querySelector('dialog.product-page-overlay').scrollTop = 300")

      find(".left-off-canvas-toggle").click

      expect(page).to have_selector ".off-canvas-wrap.move-right"
      expect(page).to have_link "Shops"
      overlay = page.evaluate_script(<<~JS)
        (() => {
          const dialog = document.querySelector("dialog.product-page-overlay");
          const { top, left } = dialog.getBoundingClientRect();
          return { top: Math.round(top), left: Math.round(left), scrollTop: dialog.scrollTop };
        })()
      JS
      # Below the top menu and next to the side menu, still showing the same part of the page.
      expect(overlay).to eq("top" => 45, "left" => 250, "scrollTop" => 300)
    end

    it "adds to the shop's cart from the product's page" do
      visit enterprise_shop_path(enterprise)
      find("#product-#{product.id} h3 a").click

      within "dialog.product-page-overlay .variant-list li" do
        click_button "Add"
        expect(page).to have_content "1 in cart"
        find("img[src*='add']").click
        expect(page).to have_content "2 in cart"
      end
      page.driver.browser.keyboard.type(:escape)

      expect(page).not_to have_selector "dialog.product-page-overlay[open]"
      expect(page).to have_selector ".cart-span", text: "2"
      within "#variant-#{variant.id}" do
        expect(page).to have_content "2 in cart"
      end
      wait_for_cart
      expect(Spree::LineItem.find_by(variant:)&.quantity).to eq 2

      # The page shows what's in the cart when it opens again.
      find("#product-#{product.id} h3 a").click
      within "dialog.product-page-overlay .variant-list li" do
        expect(page).to have_content "2 in cart"
      end
    end
  end

  describe "Viewing a product" do
    let(:taxon) { create(:taxon, name: "Tricky Taxon") }
    let(:property) { create(:property, presentation: "Fresh and Fine") }
    let(:taxon2) { create(:taxon, name: "Delicious Dandelion") }
    let(:property2) { create(:property, presentation: "Berry Bio") }
    let(:user) { create(:user, enterprise_limit: 1) }
    let(:distributor) {
      create(:distributor_enterprise, with_payment_and_shipping: true, owner: user,
                                      name: "Testing Distributor")
    }
    let(:supplier) { create(:supplier_enterprise, name: "Test Farm", long_description: "Long Dsc") }
    let(:oc1) {
      create(:simple_order_cycle, distributors: [distributor],
                                  coordinator: create(:distributor_enterprise),
                                  orders_close_at: 2.days.from_now)
    }
    let(:product) {
      create(:simple_product, enterprise_id: supplier.id, primary_taxon: taxon,
                              properties: [property], name: "Beans")
    }
    let(:product2) {
      create(:product, enterprise_id: supplier.id, primary_taxon: taxon2, properties: [property2],
                       name: "Chickpeas")
    }
    let(:variant) { product.variants.first }
    let(:variant2) { product2.variants.first }
    let(:exchange1) { oc1.exchanges.to_enterprises(distributor).outgoing.first }
    let(:order) { create(:order, distributor:) }

    before do
      pick_order order
    end

    describe "producer name is displayed" do
      before do
        exchange1.update_attribute :pickup_time, "monday"
        add_variant_to_order_cycle(exchange1, variant)
      end

      it "shows enterprise name" do
        visit shop_path
        expect(page).to have_content "from Test Farm"
        click_button "About Test Farm"
        within(".enterprise-overlay") { expect(page).to have_content "Long Dsc" }
      end

      it "shows enterprise name even when visibility is hidden" do
        supplier.visible = 'hidden'
        supplier.save
        visit shop_path
        expect(page).to have_content "from Test Farm"
        # Does not open the overlay though
        expect(page).not_to have_button "About Test Farm"
        page.find("span", text: "Test Farm").click
        expect(page).not_to have_content "Long Dsc"
      end

      context "with linked variant" do
        let(:source_variant) { create(:variant, enterprise: supplier) }

        before do
          # Producer grants distributor ability to create linked variant
          create(:enterprise_relationship, parent: supplier, child: distributor,
                                           permissions_list: [:create_linked_variants])
          source_variant.create_linked_variant(user)
        end

        it "shows source enterprise name" do
          visit shop_path
          expect(page).to have_content "from Test Farm"
          click_button "About Test Farm"
          within(".enterprise-overlay") { expect(page).to have_content "Long Dsc" }
        end
      end
    end

    describe "viewing HTML product descriptions" do
      before do
        exchange1.update_attribute :pickup_time, "monday"
        add_variant_to_order_cycle(exchange1, variant)
      end

      it "shows HTML product description and truncates it correctly" do
        pending "#10685"
        product.description = '<p><b>Formatted</b> product description: Lorem ipsum dolor sit amet,
                              consectetur adipiscing elit. Morbi venenatis metus diam,
                               eget scelerisque nibh auctor non. </p> Link to an ' \
                              '<a href="http://google.fr">external site</a>' \
                              '<img src="https://www.openfoodnetwork.org/wp-content/uploads/2019/' \
                              '05/logo-ofn-global-web@2x.png" alt="open food network logo" />'
        product.save!

        visit shop_path
        expect(page).to have_content product.name

        # It truncates a long product description.
        within_product_description(product) do
          expect(html).to include "<b>Formatted</b> product description: Lorem ipsum"
          expect(page).to have_content "..."
        end
        within_product_modal(product) do
          expect(html).to include product.description
          expect(find_link('external site')[:target]).to eq('_blank')
        end
      end

      it "does not show unsecure HTML" do
        product.description = "<script>alert('Dangerous!');</script><p>Safe</p>"
        product.save!

        visit shop_path
        expect(page).to have_content product.name

        within_product_description(product) do
          expect(html).to include "<p>Safe</p>"
          expect(html).not_to include "<script>alert('Dangerous!');</script>"
          expect(page).to have_content "alert('Dangerous!'); Safe"
        end
        within_product_modal(product) do
          expect(html).to include "<p>Safe</p>"
          expect(html).not_to include "<script>alert('Dangerous!');</script>"
          expect(page).to have_content "alert('Dangerous!'); Safe"
        end
      end

      it "opens link in product description inside another window" do
        product.description = "<a href='https://api.rubyonrails.org/'>external site</a>"
        product.save!

        visit shop_path
        expect(find_link('external site')[:target]).to eq('_blank')
      end

      it "loads and clears the product modal in the dynamic modal container" do
        visit shop_path

        expect(page).not_to have_selector("#shop-product-modal-container .reveal-modal")

        open_product_modal(product)

        within("#shop-product-modal-container .reveal-modal") do
          expect(page).to have_content(product.name)
        end

        close_modal(within_selector: '#shop-product-modal-container')
        expect(page).not_to have_selector("#shop-product-modal-container .reveal-modal")
      end

      context "product grid view" do
        before { distributor.update!(preferred_shopfront_product_display: "grid") }

        let(:other_supplier) { create(:supplier_enterprise, name: "Other Farm") }
        let(:product3) {
          create(:simple_product, enterprise_id: supplier.id, name: "Tomatoes")
        }
        let(:variant3) {
          product3.variants.first
        }
        let(:variant4) {
          create(:variant, product: product3, enterprise: other_supplier)
        }

        before do
          exchange1.update_attribute :pickup_time, "monday"
          add_variant_to_order_cycle(exchange1, variant)
          add_variant_to_order_cycle(exchange1, variant2)
          add_variant_to_order_cycle(exchange1, variant3)
          add_variant_to_order_cycle(exchange1, variant4)
        end

        it "displays products in a grid, with button for single variant product" do
          product.description = "<script>alert('Dangerous!');</script><p>Safe</p>"
          product.save!

          visit shop_path

          expect(page).to have_selector(".product-item", count: 3)
          expect(page).to have_content("Beans")
          expect(page).to have_content("Chickpeas")
          expect(page).to have_content("Tomatoes")
          expect(page).not_to have_selector("#shop-products-pagination")

          within(".product-item", text: "Beans") do
            expect(page).to have_selector(".producer", text: "Test Farm")
            expect(page).to have_selector(".product-name", text: "Beans | ")
            expect(page).to have_selector(".price", text: "$19.99")
            expect(page).to have_selector(".unit-price")
          end

          # A product with mutiple producers and with several variants
          # - Multiple producers as producer name
          # - no single price or unit price to show,
          within(".product-item", text: "Tomatoes") do
            expect(page).to have_selector(".producer", text: "Multiple producers")
            expect(page).to have_selector(".product-name", text: "Tomatoes | multiple options")
            expect(page).to have_selector(".prices", text: /\Afrom \$/)
            expect(page).not_to have_selector(".unit-price")
          end

          # Add button is only displayed for single variant product
          expect(page).to have_selector(".add-variant", count: 2)

          # Product page
          click_link product.name
          expect(page).to have_current_path enterprise_product_path(distributor, product)
          within(".product-page") do
            expect(page).to have_content product.name

            # No insecure HTML
            expect(html).to include "<p>Safe</p>"
            expect(html).not_to include "<script>alert('Dangerous!');</script>"
            expect(page).to have_content "alert('Dangerous!'); Safe"

            # Product properties
            expect(page).to have_selector("span", text: "Fresh and Fine")
          end
        end

        it "displays pagination" do
          stub_const("ProductsController::PER_PAGE", 1)

          visit shop_path

          within "#shop-products" do
            expect(page).to have_content("1-1 of 3 products")
            seen = [find(".product-item .product-name").text]

            within "#shop-products-pagination" do
              expect(page).to have_selector("a[aria-current=page]", text: "1")
              expect(page).to have_selector("a[aria-label=Previous][aria-disabled]")
              expect(page).to have_link("3")

              click_link "2"
            end
            expect(page).to have_selector("a[aria-current=page]", text: "2")
            seen << find(".product-item .product-name").text

            find("a[aria-label=Next]").click
            expect(page).to have_selector("a[aria-current=page]", text: "3")
            expect(page).to have_selector("a[aria-label=Next][aria-disabled]")
            seen << find(".product-item .product-name").text

            expect(seen).to match_array [/Beans/, /Chickpeas/, /Tomatoes/]
          end
        end
      end
    end

    describe "filtering in the product grid view" do
      before do
        distributor.update!(preferred_shopfront_product_display: "grid")
        exchange1.update_attribute :pickup_time, "monday"
        add_variant_to_order_cycle(exchange1, variant)
        add_variant_to_order_cycle(exchange1, variant2)
        visit shop_path
        expect(page).to have_selector(".product-item", count: 2)
      end

      it "searches products" do
        fill_in "search", with: "Chick"

        expect(page).to have_selector(".product-item", count: 1)
        expect(page).to have_selector(".product-item", text: "Chickpeas")

        find("#search ~ a.clear").click

        expect(page).to have_selector(".product-item", count: 2)
      end

      it "says when no products match the search" do
        fill_in "search", with: "Nothing like this"

        expect(page).to have_content "Sorry, no results found"
        expect(page).not_to have_selector(".product-item")
      end

      it "filters products by taxon and property, then clears all" do
        within "#shop-tabs .sticky-shop-filters-container .taxon-selectors" do
          toggle_filter taxon.name
        end

        expect(page).to have_selector(".product-item", count: 1)
        expect(page).to have_selector(".product-item", text: "Beans")

        within "#shop-tabs .sticky-shop-filters-container .taxon-selectors" do
          toggle_filter taxon.name
        end

        expect(page).to have_selector(".product-item", count: 2)

        within "#shop-tabs .sticky-shop-filters-container .property-selectors" do
          toggle_filter property2.presentation
        end

        expect(page).to have_selector(".product-item", count: 1)
        expect(page).to have_selector(".product-item", text: "Chickpeas")

        fill_in "search", with: "Beans"
        expect(page).not_to have_selector(".product-item")

        find(".search-alert a.clear-all").click

        expect(page).to have_selector(".product-item", count: 2)
      end
    end
  end

  def within_product_modal(product, &)
    open_product_modal(product)
    modal_should_be_open_for product
    within("#shop-product-modal-container .reveal-modal", &)
    close_modal(within_selector: '#shop-product-modal-container')
    expect(page).not_to have_selector("#shop-product-modal-container .reveal-modal")
  end

  def within_product_description(product, &)
    within("#product-#{product.id} .product-description", &)
  end
end
