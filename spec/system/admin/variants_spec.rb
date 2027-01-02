# frozen_string_literal: true

require 'system_helper'

RSpec.describe '
    As an admin
    I want to manage product variants
' do
  include AuthenticationHelper
  include WebHelper
  include FileHelper

  let!(:taxon) { create(:taxon) }

  describe "new variant" do
    it "creating a new variant" do
      # Given a product
      product = create(:simple_product)

      # When I create a variant on the product
      login_as_admin
      visit admin_product_variants_path product
      click_link 'New Variant'

      tomselect_select("Volume (L)", from: "Unit scale")
      click_on "Unit" # activate popout
      # Unit popout
      fill_in "Unit value", with: "1"
      fill_in 'Price', with: 2.5
      select taxon.name, from: "variant_primary_taxon_id"
      select2_select product.variants.first.enterprise.name, from: "variant_enterprise_id"

      click_button 'Create'

      # Then the variant should have been created
      expect(page).to have_content "Variant \"#{product.name}\" has been successfully created!"

      new_variant = Spree::Variant.last
      expect(new_variant.unit_value).to eq(1)
      expect(new_variant.variant_unit).to eq("volume")
      expect(new_variant.variant_unit_scale).to eq(1) # Liter
      expect(new_variant.price).to eq(2.5)
      expect(new_variant.primary_taxon).to eq(taxon)
      expect(new_variant.enterprise).to eq(product.variants.first.enterprise)
    end

    it "creating a new variant from product variant page with filter" do
      # Given a product with a unit-related option type
      product = create(:simple_product)
      filter = { producerFilter: 2 }

      # When I create a variant on the product
      login_as_admin
      visit admin_product_variants_path(product, filter)

      click_link 'New Variant'

      uri = URI.parse(current_url)
      expect("#{uri.path}?#{uri.query}").to eq new_admin_product_variant_path(product, filter)

      # Cancel link should include product filter
      expected_cancel_url = Regexp.new(
        Regexp.escape(admin_product_variants_path(product, filter))
      )
      expect(page).to have_link('Cancel', href: expected_cancel_url)
    end

    it "creating a new variant with non-weight unit type" do
      # Given a product with a unit-related option type
      product = create(:simple_product)

      # When I create a variant on the product
      login_as_admin
      visit admin_product_variants_path product

      click_link 'New Variant'

      tomselect_select("Volume (L)", from: "Unit scale")
      click_on "Unit" # activate popout
      # Unit popout
      fill_in "Unit value", with: "1"
      fill_in 'Price', with: 2.5
      select taxon.name, from: "variant_primary_taxon_id"
      select2_select product.variants.first.enterprise.name, from: "variant_enterprise_id"

      # Expect variant_weight to accept 3 decimal places
      fill_in 'variant_weight', with: '1.234'
      click_button 'Create'

      # Then the variant should have been created
      expect(page).to have_content "Variant \"#{product.name}\" has been successfully created!"
    end

    it "show validation errors if present" do
      product = create(:simple_product)
      login_as_admin
      visit admin_product_variants_path product
      click_link 'New Variant'

      tomselect_select("Volume (L)", from: "Unit scale")
      fill_in 'Price', with: 2.5
      select taxon.name, from: "variant_primary_taxon_id"
      select2_select product.variants.first.enterprise.name, from: "variant_enterprise_id"

      click_on "Unit" # activate popout
      # Unit popout
      fill_in "Unit value", with: "0"
      # fill_in 'unit_value_human', with: 0
      click_button 'Create'

      expect(page).to have_content "Unit value must be greater than 0"
    end
  end

  describe "viewing product variant" do
    it "when the product page has a product filter" do
      # Given a product with a unit-related option type
      product = create(:simple_product)
      filter = { producerFilter: 2 }

      # When I create a variant on the product
      login_as_admin
      visit admin_product_variants_path(product, filter)

      expected_new_url = Regexp.new(
        Regexp.escape(new_admin_product_variant_path(product, filter))
      )
      expect(page).to have_link("New Variant", href: expected_new_url)

      expected_show_delete_url = Regexp.new(
        Regexp.escape(admin_product_variants_path(product, { deleted: 'on' }.merge(filter)))
      )
      expect(page).to have_link("Show Deleted", href: expected_show_delete_url)

      # Variant link should include product filter
      variant = product.variants.first

      expected_edit_url = Regexp.new(
        Regexp.escape(edit_admin_product_variant_path(product, variant, filter))
      )
      expect(page).to have_link(class: 'icon-edit', href: expected_edit_url)

      expected_delete_url = Regexp.new(
        Regexp.escape(admin_product_variant_path(product, variant, filter))
      )
      expect(page).to have_link(class: 'icon-trash', href: expected_delete_url)
    end
  end

  describe "editing unit value and description for a variant" do
    it "when the product variant page has product filter" do
      product = create(:simple_product)
      filter = { producerFilter: 2 }

      # When I create a variant on the product
      login_as_admin
      visit admin_product_variants_path(product, filter)
      page.find('table.index .icon-edit').click

      # Cancel link should include product filter
      expected_cancel_url = Regexp.new(
        Regexp.escape(admin_product_variants_path(product, filter))
      )
      expect(page).to have_link('Cancel', href: expected_cancel_url)
    end

    it "when variant_unit is weight" do
      # Given a product with unit-related option types, with a variant
      product = create(:simple_product)
      variant = product.variants.first
      variant.update( unit_value: 1, unit_description: 'foo', variant_unit: "weight",
                      variant_unit_scale: "1")

      # When I view the variant
      login_as_admin
      visit admin_product_variants_path product

      page.find('table.index .icon-edit').click

      # And I should see unit value and description fields for the unit-related option value
      click_on "Unit" # activate popout
      expect(page).to have_field "Unit value", with: "1 foo"

      # When I update the fields and save the variant
      click_on "Unit" # activate popout
      # Unit popout
      fill_in "Unit value", with: "123 bar"

      click_button 'Update'
      expect(page).to have_content %(Variant "#{product.name}" has been successfully updated!)

      # Then the unit value and description should have been saved
      variant.reload
      expect(variant.unit_value).to eq(123)
      expect(variant.unit_description).to eq('bar')
    end

    it "can update unit_description when variant_unit is items" do
      product = create(:simple_product)
      variant = product.variants.first
      variant.update(unit_description: 'foo', variant_unit: "items", variant_unit_name: "bunches")

      login_as_admin
      visit edit_admin_product_variant_path(product, variant)

      expect(page).to have_field "variant_weight"
      click_on "Unit" # activate popout
      expect(page).to have_field "Unit value", with: "1 foo"

      click_on "Unit" # activate popout
      # Unit popout
      fill_in "Unit value", with: "123 bar"
      fill_in "variant_weight", with: "1.234"

      click_button 'Update'
      expect(page).to have_content %(Variant "#{product.name}" has been successfully updated!)
      expect(variant.reload.unit_description).to eq('bar')
    end

    context "with ES as a locale" do
      let(:product) { create(:simple_product) }
      let(:variant) { product.variants.first }

      before do
        allow(I18n).to receive(:default_locale).and_return(:es)

        variant.update( unit_value: 1, unit_description: 'foo' )

        # When I view the variant
        login_as_admin
        visit admin_product_variants_path product
      end

      shared_examples "with localization" do |localized, decimal_mark, thousands_separator,
        expected_price|
        context "set to #{localized}" do
          before do
            allow(Spree::Config).to receive(:enable_localized_number?).and_return localized
            Spree::Config[:currency_decimal_mark] = decimal_mark
            Spree::Config[:currency_thousands_separator] = thousands_separator
          end

          it "when variant_unit is weight" do
            expect(variant.price).to eq(19.99)

            # Given a product with unit-related option types, with a variant
            page.find('table.index .icon-edit').click

            # assert on the price field
            expect(page).to have_field "variant_price", with: "19,99"

            # When I update the fields and save the variant
            fill_in "variant_price", with: "12,50"
            click_button 'Actualizar'
            expect(page).to have_content \
              %(Variant "#{product.name}" ha sido actualizado exitosamente)

            # Then the variant price should have been updated
            expect(variant.reload.price).to eq(expected_price)
          end
        end
      end

      it_behaves_like "with localization", false, ".", ",", 12.50
      it_behaves_like "with localization", true, ".", ",", 1250
      it_behaves_like "with localization", false, ",", ".", 12.50
      it_behaves_like "with localization", true, ",", ".", 12.50
    end
  end

  describe "editing supplier" do
    let(:product) { create(:simple_product) }
    let(:variant) { product.variants.first }

    before do
      login_as_admin
    end

    it "updates the supplier" do
      new_supplier = create(:supplier_enterprise)
      visit edit_admin_product_variant_path(product, variant)

      select2_select new_supplier.name, from: "variant_enterprise_id"

      click_button 'Update'

      expect(page).to have_content %(Variant "#{product.name}" has been successfully updated!)
      expect(variant.reload.enterprise).to eq(new_supplier)
    end
  end

  describe "editing on hand and on demand values" do
    let(:product) { create(:simple_product) }
    let(:variant) { product.variants.first }

    before do
      login_to_admin_section
    end

    it "allows changing the on_hand value" do
      visit edit_admin_product_variant_path(product, variant)

      expect(page).to have_field "variant_on_hand", with: variant.on_hand
      expect(page).to have_unchecked_field "variant_on_demand"

      fill_in "variant_on_hand", with: "123"
      click_button 'Update'
      expect(page).to have_content %(Variant "#{product.name}" has been successfully updated!)
    end

    it "allows changing the on_demand value" do
      visit edit_admin_product_variant_path(product, variant)
      check "variant_on_demand"

      # on_hand reflects the change in on_demand
      expect(page).to have_field "variant_on_hand", with: "Infinity", disabled: true

      click_button 'Update'
      expect(page).to have_content %(Variant "#{product.name}" has been successfully updated!)
    end

    it "memorizes on_hand value previously entered if enabling and disabling on_demand" do
      visit edit_admin_product_variant_path(product, variant)
      fill_in "variant_on_hand", with: "123"
      check "variant_on_demand"
      uncheck "variant_on_demand"

      # on_hand shows the memorized value, not the original DB value
      expect(page).to have_field "variant_on_hand", with: "123"
    end
  end

  it "soft-deletes variants" do
    product = create(:simple_product)
    variant = create(:variant, product:)

    login_as_admin
    visit admin_product_variants_path product

    within "tr#spree_variant_#{variant.id}" do
      accept_alert do
        page.find('a.delete-resource').click
      end
    end

    expect(page).not_to have_selector "tr#spree_variant_#{variant.id}"
    expect(variant.reload.deleted_at).not_to be_nil
  end

  it "explains why the product's only variant can't be deleted" do
    product = create(:simple_product)
    variant = product.variants.first

    login_as_admin
    visit admin_product_variants_path product

    within "tr#spree_variant_#{variant.id}" do
      accept_alert do
        page.find('a.delete-resource').click
      end
    end

    within ".flash-container" do
      expect(page).to have_content "Product must have at least one variant"
      click_button "Dismiss"
    end
    expect(page).not_to have_content "Product must have at least one variant"
    expect(page).to have_selector "tr#spree_variant_#{variant.id}"
    expect(variant.reload.deleted_at).to be_nil
  end

  describe "editing variant attributes" do
    let!(:variant) { create(:variant, variant_unit: "weight", variant_unit_scale: "1") }
    let(:product) { variant.product }
    let!(:tax_category) { create(:tax_category) }

    before do
      login_as_admin
      visit edit_admin_product_variant_path product, variant
    end

    it "editing display name for a variant" do
      # It should allow the display name to be changed
      expect(page).to have_field "variant_display_name"
      click_on "Unit" # activate popout
      expect(page).to have_field "variant_display_as"

      # When I update the fields and save the variant
      fill_in "variant_display_name", with: "Display Name"
      click_on "Unit" # activate popout
      fill_in "variant_display_as", with: "Display As This"

      click_button 'Update'
      expect(page).to have_content %(Variant "#{product.name}" has been successfully updated!)

      # Then the displayed values should have been saved
      variant.reload
      expect(variant.display_name).to eq("Display Name")
      expect(variant.display_as).to eq("Display As This")
    end

    it "editing weight for a variant" do
      # It should allow the weight to be changed
      click_on "Unit" # activate popout
      expect(page).to have_field "Unit value"

      # When I update the fields and save the variant with invalid value
      fill_in "Unit value", with: "1.234"
      click_button 'Update'

      # Then the displayed values should have been saved
      expect(variant.reload.unit_value).to eq(1.234)
    end

    context "editing variant tax category" do
      it "editing variant tax category" do
        select2_select tax_category.name, from: 'variant_tax_category_id'
        click_button 'Update'

        expect(variant.reload.tax_category).to eq tax_category
      end
    end
  end

  describe "image upload" do
    let!(:variant) { create(:variant, variant_unit: "weight", variant_unit_scale: "1") }
    let(:product) { variant.product }
    let(:image_subtitle) { "A square size starting from 440px by 440px is recommended." }

    before do
      login_as_admin
      visit edit_admin_product_variant_path product, variant
    end

    it "shows the image upload prompt when no image is present" do
      expect(page).to have_content image_subtitle
      expect(page).to have_content "Upload image"
    end

    it "uploads the image to the variant and navigates to the image edit page" do
      attach_file "image[attachment]", white_logo_path, visible: false

      expect(page).to have_content /Image has been successfully created/
      expect(variant.reload.image).to be_present
      expect(page).to have_current_path(
        %r{/admin/products/#{product.id}/images/#{variant.reload.image.id}/edit}
      )
    end

    it "shows the image preview when an image is present" do
      Spree::Image.create!(attachment: white_logo_file, viewable: variant, alt: "White logo")

      visit edit_admin_product_variant_path product, variant

      find("img[alt='White logo']").hover

      expect(page).to have_content "Edit"
      expect(page).not_to have_content image_subtitle
    end

    it "opens the image edit page when the image tile itself is clicked" do
      Spree::Image.create!(attachment: white_logo_file, viewable: variant, alt: "White logo")

      visit edit_admin_product_variant_path product, variant

      find("img[alt='White logo']").click

      expect(page).to have_current_path(
        %r{/admin/products/#{product.id}/images/#{variant.reload.image.id}/edit}
      )
      expect(page).to have_content "Edit image for"
    end

    it "keeps the image on the variant when updated from the image edit page" do
      Spree::Image.create!(attachment: white_logo_file, viewable: variant)

      visit edit_admin_product_image_path(
        product, variant.reload.image, variant_id: variant.id
      )

      fill_in "image[alt]", with: "Updated alt text"
      click_button "Save"

      expect(page).to have_current_path edit_admin_product_variant_path(product, variant)
      expect(variant.reload.image.alt).to eq "Updated alt text"
      expect(variant.reload.image.viewable_type).to eq "Spree::Variant"
      expect(variant.reload.image.viewable_id).to eq variant.id
    end

    describe "the image edit page" do
      before { Spree::Image.create!(attachment: white_logo_file, viewable: variant) }

      def visit_image_edit_page
        visit edit_admin_product_image_path(
          product, variant.reload.image, variant_id: variant.id
        )
      end

      context "when the variant has a display name" do
        before { variant.update!(display_name: "Small bag") }

        it "titles the page with both names and prefills the caption with the variant name" do
          visit_image_edit_page

          expect(page).to have_content "Edit image for \"#{product.name} - Small bag\""
          expect(page).to have_field "image[caption]", with: "Small bag"
        end
      end

      context "when the variant has no display name" do
        it "titles the page with the product name and leaves the caption empty" do
          visit_image_edit_page

          expect(page).to have_content "Edit image for \"#{product.name}\""
          expect(page).to have_field "image[caption]", with: ""
        end
      end

      it "previews a replacement file without uploading it, then saves it" do
        visit_image_edit_page

        attach_file "image_attachment", black_logo_path, make_visible: true

        expect(page).to have_content "logo-black.png"
        expect(wait_until { preview_image_rendered? }).to be true
        expect(variant.reload.image.attachment.filename.to_s).to eq "logo-white.png"

        click_button "Save"

        expect(page).to have_current_path edit_admin_product_variant_path(product, variant)
        expect(variant.reload.image.attachment.filename.to_s).to eq "logo-black.png"
        expect(variant.reload.image.viewable_type).to eq "Spree::Variant"
      end

      it "deletes the image without a confirmation dialog" do
        visit_image_edit_page

        click_link "Delete permanently"

        expect(page).to have_current_path edit_admin_product_variant_path(product, variant)
        expect(variant.reload.image).to be_nil
        expect(page).to have_content image_subtitle
        expect(page).to have_content "Upload image"
      end
    end

    # A variant that hasn't been saved yet has no id to upload against, so the
    # widget is only offered once the variant exists.
    context "on the new variant page" do
      it "does not offer an image upload until the variant exists" do
        login_as_admin
        visit new_admin_product_variant_path(product)

        expect(page).to have_content "New Variant"
        expect(page).not_to have_selector "[data-controller='upload-image']"
        expect(page).not_to have_selector "input[name='image[attachment]']"
        expect(page).not_to have_content image_subtitle
        expect(page).not_to have_content "Upload image"
      end

      it "keeps the form intact and creates no orphaned image, then allows upload" do
        login_as_admin
        visit new_admin_product_variant_path(product)

        tomselect_select("Weight (g)", from: "Unit scale")
        click_on "Unit" # activate popout
        fill_in "Unit value", with: "500"
        fill_in 'Price', with: 3.5
        select taxon.name, from: "variant_primary_taxon_id"
        select2_select variant.enterprise.name, from: "variant_enterprise_id"

        # There is deliberately no upload field here; if one is ever rendered again,
        # this fails rather than silently uploading against a nil id.
        expect(page).not_to have_selector "input[name='image[attachment]']", visible: :all
        expect(Spree::Image.count).to eq 0

        expect(page).to have_field "Price", with: "3.5"

        expect { click_button 'Create' }.to change { product.variants.reload.count }.by(1)
        expect(page).to have_content "has been successfully created!"
        expect(Spree::Image.count).to eq 0

        new_variant = product.variants.reload.order(:id).last
        visit edit_admin_product_variant_path(product, new_variant)

        expect(page).to have_content image_subtitle
        expect(page).to have_content "Upload image"

        attach_file "image[attachment]", white_logo_path, visible: false

        expect(page).to have_content /Image has been successfully created/
        expect(new_variant.reload.image).to be_present
        expect(new_variant.image.viewable).to eq new_variant
      end
    end
  end
end
