# frozen_string_literal: true

RSpec.describe ShopVariantListComponent, type: :component do
  subject(:render_list) do
    render_inline(described_class.new(product:, variants_in_cart:, low_stock_display: false))
  end

  let(:producer) { build_stubbed(:enterprise, name: "Fred's Farm", permalink: "freds-farm") }
  let(:variants_in_cart) { Hash.new(ViewData::CartItem.empty) }

  def build_variant(**overrides)
    ViewData::Variant.new(
      id: 1, on_demand: false, on_hand: 3, display_name: "Borlotti", name_to_display: "Borlotti",
      unit_to_display: "1kg", price: 10, price_with_fees: 12,
      display_price_with_fees: "$12.00", unit_price: UnitPrice.new(build_stubbed(:variant)),
      display_unit_price: "$12.00", fees: [], enterprise: producer, producer:,
      product: ViewData::SimpleProduct.new(id: 1, name: "Beans", group_buy: false)
    ).with(**overrides)
  end

  def fee_amount(fee_type, name, amount)
    OpenFoodNetwork::EnterpriseFeeCalculator::FeeAmount.new(fee_type:, name:, amount:)
  end

  def build_product(variants)
    ViewData::Product.new(id: 1, name: "Beans", description: nil, image: nil, images: [],
                          variant_images: [], properties_including_inherited: [], variants:,
                          group_buy: false, to_param: "1-beans")
  end

  context "when the variants come from one producer" do
    let(:product) { build_product([build_variant(id: 1), build_variant(id: 2)]) }

    it "lists each variant with its price" do
      render_list

      expect(page).to have_selector "li", count: 2
      expect(page).to have_selector ".variant-name", text: "Borlotti"
      expect(page).to have_selector ".prices", text: "$12.00"
      expect(page).to have_selector ".unit-price"
    end

    # The caller names the producer once above the list instead.
    it "doesn't name the producer on every row" do
      render_list

      expect(page).not_to have_selector ".variant-producer"
    end
  end

  context "when the variants come from different producers" do
    let(:other) { build_stubbed(:enterprise, name: "Another Farm", permalink: "another-farm") }
    let(:product) {
      build_product([build_variant(id: 1), build_variant(id: 2, producer: other)])
    }

    it "names each producer on its own row" do
      render_list

      expect(page).to have_selector ".variant-producer", text: "from Fred's Farm"
      expect(page).to have_selector ".variant-producer", text: "from Another Farm"
      expect(page).not_to have_button "Fred's Farm"
    end

    it "opens the overlay about each producer on the product page" do
      render_inline(described_class.new(product:, variants_in_cart:, low_stock_display: false,
                                        producer_overlay: true))

      expect(page).to have_selector ".variant-producer", text: "from Fred's Farm"
      expect(page).to have_button "Fred's Farm"
      expect(page).to have_button "Another Farm"
    end
  end

  context "when a variant has no name of its own" do
    let(:product) { build_product([build_variant(display_name: nil)]) }

    it "shows the unit without the name separator" do
      render_list

      expect(page).not_to have_selector ".variant-name"
      expect(page).to have_selector ".variant-unit", text: "1kg"
      expect(page).not_to have_content "|"
    end
  end

  describe "the price breakdown" do
    let(:product) {
      build_product([build_variant(
        id: 7, price: 10, price_with_fees: 12, display_price_with_fees: "$12.00",
        fees: [
          fee_amount(:admin, "Hub admin", 1.0),
          fee_amount(:admin, "Coordinator admin", 0.5),
          fee_amount(:sales, "Markup", 0.5),
        ]
      )])
    }

    it "lists the item cost and each fee" do
      render_list

      breakdown = page.find("#price-breakdown-7[popover]")
      expect(breakdown.all("dl > div").map { |row| row.text.squish }).to eq [
        "Item cost $10.00", "Hub admin $1.00", "Coordinator admin $0.50", "Markup $0.50",
        "= $12.00"
      ]
      expect(page).to have_selector(
        "button[popovertarget='price-breakdown-7']" \
        "[aria-label='Price breakdown of Beans - Borlotti - 1kg']"
      )
    end

    it "explains the unit price" do
      render_list

      expect(page).to have_selector(
        "button[popovertarget='unit-price-info-7']" \
        "[aria-label='About the unit price of Beans - Borlotti - 1kg']"
      )
      expect(page).to have_selector "#unit-price-info-7[popover]", text: "compare the price"
    end
  end

  describe "the add to cart widget" do
    let(:product) { build_product([build_variant(id: 7)]) }
    let(:variants_in_cart) { { 7 => ViewData::CartItem.new(quantity: 2, max_quantity: nil) } }

    it "starts with the quantity already in the cart" do
      render_list

      expect(page).to have_selector "#variant-7", text: "2 in cart"
    end

    context "in the admin preview" do
      subject(:render_list) do
        render_inline(described_class.new(product:, variants_in_cart: {},
                                          low_stock_display: nil, preview: true))
      end

      it "can't add to the cart" do
        render_list

        expect(page).to have_selector "button[aria-disabled='true']", text: "Add"
        expect(page).not_to have_selector "#variant-7"
        expect(page).not_to have_selector "[data-controller='add-to-cart']"
      end
    end
  end
end
