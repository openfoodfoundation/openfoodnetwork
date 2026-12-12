# frozen_string_literal: true

require "system_helper"

RSpec.describe 'As an enterprise user, I can perform actions on the products screen' do
  include AdminHelper
  include WebHelper
  include AuthenticationHelper
  include FileHelper

  let(:enterprise) { create(:supplier_enterprise, name: "My Enterprise") }
  let(:user) { create(:user, enterprises: [enterprise]) }

  before do
    login_as user
  end

  describe "column selector" do
    let!(:product) { create(:simple_product) }

    context "with one enterprise only" do
      before do
        visit admin_products_url
      end

      it "hides column and remembers saved preference" do
        # Open dropdown
        ofn_drop_down("Columns").click

        # Name shows by default
        expect(page).to have_checked_field "Name"
        expect(page).to have_selector "th", text: "Name"
        expect_other_columns_visible

        # Enterprise is hidden by if only one enterprise is present
        expect(page).to have_unchecked_field "Producer"
        expect(page).not_to have_selector "th", text: "Enterprise"

        # Show Enterprise column
        within ofn_drop_down("Columns") do
          check "Producer"
        end

        # Preference saved
        save_preferences
        expect(page).to have_selector "th", text: "Enterprise"

        # Name is hidden
        ofn_drop_down("Columns").click
        within ofn_drop_down("Columns") do
          uncheck "Name"
        end
        expect(page).not_to have_selector "th", text: "Name"
        expect_other_columns_visible

        # Preference saved
        save_preferences

        # Preference remembered
        ofn_drop_down("Columns").click
        within ofn_drop_down("Columns") do
          expect(page).to have_unchecked_field "Name"
        end
        expect(page).not_to have_selector "th", text: "Name"
        expect_other_columns_visible
      end

      def expect_other_columns_visible
        expect(page).to have_selector "th", text: "Price"
        expect(page).to have_selector "th", text: "On Hand"
      end

      def save_preferences
        click_on "Save as default"
        # Flash appears at top level with success styling (not error), fixes #13966
        within "#flashes" do
          expect(page).to have_css ".flash.success", text: "Column preferences saved"
        end
        refresh
      end
    end

    context "with multiple enterprises" do
      let!(:enterprise2) { create(:supplier_enterprise, owner: user) }

      before { visit admin_products_url }

      it "has selected producer column by default" do
        # Enterprise shows by default
        ofn_drop_down("Columns").click
        expect(page).to have_checked_field "Producer" # TODO: rename column selector to Enterprise
        expect(page).to have_selector "th", text: "Enterprise"
      end
    end
  end

  describe "Changing enterprises, category and tax category" do
    let!(:variant_a1) {
      product_a.variants.first.tap{ |v|
        v.update! display_name: "Medium box", sku: "APL-01", price: 5.25, on_hand: 5,
                  on_demand: false, variant_unit: "weight", variant_unit_scale: 1
      } # Grams
    }
    let!(:product_a) { create(:simple_product, name: "Apples", sku: "APL-00") }

    context "when there are products" do
      before do
        create_list(:supplier_enterprise, 11, users: [user])
        create_list(:tax_category, 11)
        build_list(:taxon, 11).each_with_index do |taxon, i|
          taxon.name += " #{i}"
          taxon.save!
        end

        visit admin_products_url
      end

      it "should display search input, change the enterprise" do
        enterprise_to_select = random_producer(variant_a1)
        category_to_select = random_category(variant_a1)
        tax_category_to_select = random_tax_category

        within row_containing_name(variant_a1.display_name) do
          tomselect_search_and_select(enterprise_to_select, from: "Enterprise", remote_search: true)
          tomselect_search_and_select(category_to_select, from: "Category", remote_search: true)
          tomselect_search_and_select(
            tax_category_to_select,
            from: "Tax Category",
            remote_search: true
          )
        end

        click_button "Save changes"

        expect(page).to have_content "Changes saved"

        variant_a1.reload
        expect(variant_a1.enterprise.name).to eq(enterprise_to_select)
        expect(variant_a1.primary_taxon.name).to eq(category_to_select)
        expect(variant_a1.tax_category.name).to eq(tax_category_to_select)
      end
    end
  end

  describe "actions menu" do
    describe "edit" do
      let!(:variant_a1) {
        create(:variant,
               product: product_a,
               display_name: "Medium box",
               sku: "APL-01",
               price: 5.25)
      }
      let!(:product_a) { create(:simple_product, name: "Apples", sku: "APL-00") }

      before do
        visit admin_products_url
      end

      it "shows an actions menu with an edit link for product and variant" do
        within row_containing_name("Apples") do
          page.find(".vertical-ellipsis-menu").click
          expect(page).to have_link "Edit", href: edit_admin_product_path(product_a)
        end
        close_action_menu

        within row_containing_name("Medium box") do
          page.find(".vertical-ellipsis-menu").click
          expect(page).to have_link "Edit",
                                    href: edit_admin_product_variant_path(product_a,
                                                                          variant_a1)
        end
      end
    end

    describe "clone" do
      let!(:variant_a1) {
        create(:variant,
               product: product_a,
               display_name: "Medium box",
               sku: "APL-01",
               price: 5.25)
      }
      let(:product_a) { create(:simple_product, name: "Apples", sku: "APL-00") }

      before do
        visit admin_products_url
      end

      describe "Actions columns (clone)" do
        it "shows an actions menu with a clone link when clicking on icon for product" do
          within row_containing_name("Apples") do
            page.find(".vertical-ellipsis-menu").click
            expect(page).to have_link "Clone", href: admin_clone_product_path(product_a)
          end
          close_action_menu

          within row_containing_name("Medium box") do
            page.find(".vertical-ellipsis-menu").click
            expect(page).not_to have_link "Clone", href: admin_clone_product_path(product_a)
          end
        end
      end

      describe "Cloning product" do
        it "shows the cloned product on page when clicked on the cloned option" do
          click_product_clone "Apples"

          expect(page).to have_content "Successfully cloned the product"
          within "table.products" do
            # Product list includes the cloned product.
            expect(all_input_values).to match /COPY OF Apples/

            # And I can perform actions on the new product
            within row_containing_name "COPY OF Apples" do
              page.find(".vertical-ellipsis-menu").click
              expect(page).to have_link "Edit"
              expect(page).to have_link "Clone"
              # expect(page).to have_link "Delete" # it's not a proper link :/

              fill_in "Name", with: "My copy of Apples"
            end

            click_button "Save changes"
          end
        end
      end

      it "shows error message when cloning invalid record" do
        # The cloned product will be invalid
        product_a.update_columns(name: "L" * 254)

        # The page has not been reloaded so the product's name is still "Apples"
        click_product_clone "Apples"

        expect(page).to have_content "Product Name is too long (maximum is 255 characters)"

        within "table.products" do
          # Products does not include the cloned product.
          expect(all_input_values).not_to match /COPY OF #{'L' * 254}/
        end
      end
    end

    describe "Create linked variant" do
      let(:enterprise) { create(:supplier_enterprise, name: "My Hub Enterprise") }
      let!(:other_enterprise) { create(:supplier_enterprise, name: "Other enterprise") }
      let!(:other_variant) {
        create(:variant, display_name: "My friends box", enterprise: other_enterprise)
      }
      let!(:read_only_producer) { create(:supplier_enterprise) }
      let!(:read_only_variant) {
        create(:variant, display_name: "My readonly friends box", enterprise: read_only_producer)
      }

      let!(:enterprise_relationship) {
        # Other enterprise grants me access to manage their variant
        create(:enterprise_relationship, parent: other_enterprise, child: enterprise,
                                         permissions_list: [:manage_products])
      }

      let!(:create_linked_variants) {
        # Other producer grants me ability to create linked variant
        create(:enterprise_relationship, parent: read_only_producer, child: enterprise,
                                         permissions_list: [:create_linked_variants])
      }

      context "with create_linked_variants permission for my, and other's variants" do
        it "creates a linked variant" do
          create(:enterprise_relationship, parent: enterprise, child: enterprise,
                                           permissions_list: [:create_linked_variants])
          enterprise_relationship.permissions.create! name: :create_linked_variants

          visit admin_products_url

          # Verify readonly product image has no Edit button
          read_only_product = read_only_variant.product
          within "#image-#{read_only_product.id}" do
            expect(page).to have_selector "img"
            expect(page).not_to have_link "Edit"
          end

          # Create linked variant sourced from my friend
          within row_containing_name("My friends box") do
            page.find(".vertical-ellipsis-menu").click

            click_link "Create linked variant"
          end

          expect(page).to have_content "Successfully created linked variant"

          within "table.products" do
            # There are now two copies
            expect(all_input_values).to match /My friends box.*My friends box/
            # One of them is designated as a linked variant
            expect(page).to have_selector ".col-name .linked-variant-icon"

            last_box = page.all(row_containing_name("My friends box")).last
            # Close action menu (shouldn't need this, it should close itself)
            last_box.click

            within last_box do
              # The linked variant must be owned by the enterprise that created it
              expect(page).to have_content "My Hub Enterprise"

              # And I can perform actions on the new variant
              page.find(".vertical-ellipsis-menu").click
              expect(page).to have_link "Edit"
              expect(page).to have_selector "a", text: "Delete" # it's not a proper link

              fill_in "Name", with: "My copy of Apples"
            end
            click_button "Save changes"

            # initially obscured by the previous message, then disappears before capybara sees it.
            # expect(page).to have_content "Changes saved"
          end

          # Verify readonly variant image has no Edit button
          within("tr:has(.content)", text: "My readonly friends box") do
            within "td.col-image" do
              expect(page).to have_selector "img"
              expect(page).not_to have_link "Edit"
            end
          end

          # Create linked variant sourced from my readonly friend
          within("tr:has(.content)", text: "My readonly friends box") do
            page.find(".vertical-ellipsis-menu").click

            click_link "Create linked variant"
          end
          expect(page).to have_content "Successfully created linked variant"

          within "table.products" do
            # There are now two copies
            # One read only
            expect(page).to have_text("My readonly friends box", count: 1)

            # One editable linked variant
            within row_containing_name("My readonly friends box") do
              expect(page).to have_selector ".col-name .linked-variant-icon"
            end
          end
        end
      end

      context "without create_linked_variants permission" do
        it "does not show the option in the menu" do
          visit admin_products_url

          within row_containing_name("My friends box") do
            page.find(".vertical-ellipsis-menu").click
            expect(page).not_to have_link "Create linked variant"
          end
        end
      end
    end

    describe "delete" do
      let!(:product_a) { create(:simple_product, name: "Apples", sku: "APL-00") }
      let(:delete_option_selector) { "a[data-controller='modal-link'].delete" }
      let(:product_selector) { row_containing_name("Apples") }
      let(:variant_selector) { row_containing_name("Medium box") }
      let(:default_variant_selector) {
        "tr:has(input[aria-label=Price][value='#{product_a.price}'])"
      }

      describe "Actions columns (delete)" do
        it "shows an actions menu with a delete link when clicking on icon for product. " \
           "doesn't show delete link for the single variant" do
          visit admin_products_url

          within product_selector do
            page.find(".vertical-ellipsis-menu").click
            expect(page).to have_css(delete_option_selector)
          end
          page.find("div#content").click # to close the vertical actions menu

          # to select the default variant
          within default_variant_selector do
            page.find(".vertical-ellipsis-menu").click
            expect(page).not_to have_css(delete_option_selector)
          end
        end

        it "shows an actions menu with a delete link when clicking on icon for variant " \
           "if have multiple" do
          create(:variant,
                 product: product_a,
                 display_name: "Medium box",
                 sku: "APL-01",
                 price: 5.25)
          visit admin_products_url

          # to select the default variant
          within default_variant_selector do
            page.find(".vertical-ellipsis-menu").click
            expect(page).to have_css(delete_option_selector)
          end
          page.find("div#content").click # to close the vertical actions menu

          within variant_selector do
            page.find(".vertical-ellipsis-menu").click
            expect(page).to have_css(delete_option_selector)
          end
        end
      end

      describe "Delete Action" do
        let!(:variant_a1) {
          create(:variant,
                 product: product_a,
                 display_name: "Medium box",
                 sku: "APL-01",
                 price: 5.25)
        }
        let(:modal_selector) { "div[data-modal-target=modal]" }
        let(:dismiss_button_selector) { "button[data-action='click->flash#close']" }

        context "when 'keep product/variant' is selected" do
          it 'should not delete the product/variant' do
            visit admin_products_url

            # Keep Product
            within product_selector do
              page.find(".vertical-ellipsis-menu").click
              page.find(delete_option_selector).click
            end

            within modal_selector do
              click_button "Keep product"
            end

            expect(page).not_to have_content "Delete Product"
            expect(page).to have_selector(product_selector)

            # Keep Variant
            within variant_selector do
              page.find(".vertical-ellipsis-menu").click
              page.find(delete_option_selector).click
            end
            within modal_selector do
              click_button "Keep variant"
            end

            expect(page).not_to have_content("Delete Variant")
            expect(page).to have_selector(variant_selector)
          end
        end

        context "when 'delete product/variant' is selected" do
          let(:success_flash_message_selector) { "div.flash.success" }
          let(:error_flash_message_selector) { "div.flash.error" }
          it 'should successfully delete the product/variant' do
            visit admin_products_url
            # Delete Variant
            within variant_selector do
              page.find(".vertical-ellipsis-menu").click
              page.find(delete_option_selector).click
            end

            within modal_selector do
              click_button "Delete variant"
            end

            expect(page).not_to have_content("Delete variant")
            expect(page).not_to have_selector(variant_selector)
            within success_flash_message_selector do
              expect(page).to have_content("Successfully deleted the variant")
              page.find(dismiss_button_selector).click
            end

            # Delete product
            within product_selector do
              page.find(".vertical-ellipsis-menu").click
              page.find(delete_option_selector).click
            end
            within modal_selector do
              click_button "Delete product"
            end
            expect(page).not_to have_content("Delete product")
            expect(page).not_to have_selector(product_selector)
            within success_flash_message_selector do
              expect(page).to have_content("Successfully deleted the product")
            end
          end

          it 'should be failed to delete the product/variant' do
            visit admin_products_url
            allow_any_instance_of(Spree::Product).to receive(:destroy).and_return(false)
            allow_any_instance_of(Spree::Variant).to receive(:destroy).and_return(false)

            # Delete Variant
            within variant_selector do
              page.find(".vertical-ellipsis-menu").click
              page.find(delete_option_selector).click
            end

            within modal_selector do
              click_button "Delete variant"
            end

            within error_flash_message_selector do
              expect(page).to have_content("Unable to delete the variant")
              page.find(dismiss_button_selector).click
            end

            # Delete product
            within product_selector do
              page.find(".vertical-ellipsis-menu").click
              page.find(delete_option_selector).click
            end
            within modal_selector do
              click_button "Delete product"
            end
            within error_flash_message_selector do
              expect(page).to have_content("Unable to delete the product")
            end
          end
        end

        context 'a shipped product' do
          let!(:order) { create(:shipped_order, line_items_count: 1) }
          let!(:line_item) { order.reload.line_items.first }

          context "a deleted line item from a shipped order" do
            before do
              login_as_admin
              visit admin_products_url

              # Delete Variant
              within variant_selector do
                page.find(".vertical-ellipsis-menu").click
                page.find(delete_option_selector).click
              end

              within modal_selector do
                click_button "Delete variant"
              end
            end

            it 'keeps the line item on the order (admin)' do
              visit edit_admin_order_path(order)

              expect(page).to have_content(line_item.product.name.to_s)
            end
          end
        end
      end
    end

    describe "Preview" do
      let(:product) { create(:product, name: "Apples") }
      let!(:variant) { create(:variant, product:) }

      it "show product preview modal" do
        visit admin_products_url

        within row_containing_name("Apples") do
          open_action_menu
          click_link "Preview"
        end

        expect(page).to have_content("Product preview")

        within "#product-preview-modal" do
          # Shop tab
          expect(page).to have_selector("h3", text: "Apples")
          add_buttons = page.all(".add-variant")
          expect(add_buttons.length).to eql(2)

          # Product Details tab
          find("a", text: "Product details").click # click_link doesn't work
          expect(page).to have_selector("h3", text: "Apples")
          expect(page).to have_selector(".product-img")

          # Closing the modal
          click_button "Close"
        end

        expect(page).not_to have_content("Product preview")
      end

      context "when the user's shop displays products as a grid" do
        before do
          create(:distributor_enterprise, owner: user, preferred_shopfront_product_display: "grid")
        end

        it "shows the product as a tile of the shop grid" do
          visit admin_products_url

          within row_containing_name("Apples") do
            open_action_menu
            click_link "Preview"
          end

          within "#product-preview-modal" do
            expect(page).to have_content "Apples | multiple options"
            expect(page).to have_content "from $19.99"
            expect(page).not_to have_link "Apples"

            click_button "Select"
            within ".variant-modal" do
              expect(page).to have_content "Apples"
              expect(page).to have_button "Add", count: 2

              # Nothing is added to the cart
              click_button "Add", match: :first
              expect(page).to have_button "Add", count: 2

              click_button "Close"
            end
            expect(page).not_to have_button "Add"

            # The preview itself is still open
            expect(page).to have_content "Product preview"

            # Escape closes the overlay, but not the preview around it
            click_button "Select"
            find(".variant-modal").send_keys(:escape)
            expect(page).not_to have_button "Add"
            expect(page).to have_content "Product preview"

            find("a", text: "Product details").click
            expect(page).to have_selector "h3", text: "Apples"
          end
        end
      end

      context "with product pages", feature: "product-pages" do
        it "shows the product's page as its details" do
          variant.update!(display_name: "Big box")

          visit admin_products_url

          within row_containing_name("Apples") do
            open_action_menu
            click_link "Preview"
          end

          within "#product-preview-modal" do
            expect(page).to have_content("Product preview")

            # Shop tab
            expect(page).to have_selector(".summary h3", text: "Apples")
            expect(page).to have_selector(".add-variant", count: 2)

            # Product Details tab
            find("a", text: "Product details").click # click_link doesn't work
            within ".product-page-preview" do
              expect(page).to have_selector(".product-page-header h3", text: "Apples")
              expect(page).to have_selector(".product-images")
              expect(page).to have_selector(".variant-list li", count: 2)
              expect(page).to have_selector(".variant-name", text: "Big box")
              expect(page).to have_button("Add", count: 2)
            end

            click_button "Close"
          end

          expect(page).not_to have_content("Product preview")
        end
      end
    end
  end

  def open_action_menu
    page.find(".vertical-ellipsis-menu").click
  end

  def close_action_menu
    page.find("div#content").click
  end
end
