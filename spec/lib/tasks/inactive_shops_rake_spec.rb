# frozen_string_literal: true

RSpec.describe "inactive_shops.rake" do
  let(:shop) { create(:supplier_enterprise, name: "Quiet Farm") }
  let(:variant) { create(:variant, enterprise: shop) }
  let(:header) { "Enterprise ID,Name,Created,Last order\n" }

  def order_completed(completed_at, variant:, distributor: nil)
    order = create(:line_item, variant:).order
    # Skip callbacks: completed orders would need shipments.
    order.update_columns(completed_at:, distributor_id: distributor&.id)
  end

  def expect_output(expected, task: "ofn:inactive_shops")
    expect {
      expect { invoke_task task }.to output(expected).to_stdout
    }.to output(/inactive shops/).to_stderr
  end

  it "lists a shop once, with its most recent order" do
    order_completed(Time.zone.local(2019, 1, 1, 12), variant:)
    order_completed(Time.zone.local(2020, 1, 1, 12), variant:)

    expect_output("#{header}#{shop.id},Quiet Farm,#{shop.created_at.to_date},2020-01-01\n")
  end

  it "lists a shop which only sold variants deleted since" do
    order_completed(3.years.ago, variant:)
    variant.destroy!

    expect_output(/Quiet Farm/)
  end

  it "ignores a shop with both old and recent orders" do
    order_completed(3.years.ago, variant:)
    order_completed(1.year.ago, variant:)

    expect_output(header)
  end

  it "counts recent orders of deleted variants as activity" do
    order_completed(3.years.ago, variant:)
    deleted_variant = create(:variant, enterprise: shop)
    order_completed(1.year.ago, variant: deleted_variant)
    deleted_variant.destroy!

    expect_output(header)
  end

  it "doesn't count an abandoned cart as activity" do
    order_completed(3.years.ago, variant:)
    order_completed(nil, variant:)

    expect_output(/Quiet Farm/)
  end

  context "with a shop without completed orders" do
    it "lists a shop created more than 2 years ago" do
      shop.update!(created_at: Time.zone.local(2020, 1, 1, 12))
      order_completed(nil, variant:, distributor: shop)

      expect_output("#{header}#{shop.id},Quiet Farm,2020-01-01,\n")
    end

    it "ignores a shop created recently" do
      order_completed(nil, variant:)

      expect_output(header)
    end
  end

  it "ignores a shop created long ago with recent orders" do
    shop.update!(created_at: 3.years.ago)
    order_completed(1.year.ago, variant:)

    expect_output(header)
  end

  context "with a hub distributing another producer's products" do
    let(:hub) { create(:distributor_enterprise, name: "Quiet Hub") }

    it "lists both the hub and the producer" do
      order_completed(Time.zone.local(2020, 1, 1, 12), variant:, distributor: hub)

      expect_output(
        header + [shop, hub].sort_by(&:id).map { |enterprise|
          "#{enterprise.id},#{enterprise.name},#{enterprise.created_at.to_date},2020-01-01\n"
        }.join
      )
    end

    it "ignores a hub which stopped supplying but still distributes" do
      hub_variant = create(:variant, enterprise: hub)
      order_completed(3.years.ago, variant: hub_variant, distributor: hub)
      order_completed(1.year.ago, variant:, distributor: hub)

      expect_output(header)
    end

    it "ignores a hub which stopped distributing but still supplies" do
      hub_variant = create(:variant, enterprise: hub)
      order_completed(3.years.ago, variant: hub_variant, distributor: hub)
      order_completed(1.year.ago, variant: hub_variant)

      expect_output(header)
    end
  end

  context "with a cutoff date" do
    it "lists only shops without orders since the given date" do
      order_completed(Time.zone.local(2020, 6, 29, 12), variant:)
      other_shop = create(:supplier_enterprise, name: "Busy Farm")
      order_completed(Time.zone.local(2020, 6, 30, 12),
                      variant: create(:variant, enterprise: other_shop))

      expect_output("#{header}#{shop.id},Quiet Farm,#{shop.created_at.to_date},2020-06-29\n",
                    task: "ofn:inactive_shops[2020-06-30]")
    end

    it "applies the date to the creation of shops without completed orders" do
      shop.update!(created_at: Time.zone.local(2020, 6, 29, 12))
      create(:enterprise, created_at: Time.zone.local(2020, 6, 30, 12))

      expect_output("#{header}#{shop.id},Quiet Farm,2020-06-29,\n",
                    task: "ofn:inactive_shops[2020-06-30]")
    end

    it "accepts a date more recent than 2 years ago" do
      order_completed(1.year.ago, variant:)

      expect_output(/Quiet Farm/, task: "ofn:inactive_shops[#{1.month.ago.to_date}]")
    end

    it "rejects an invalid date" do
      expect { invoke_task "ofn:inactive_shops[30/06/2020]" }.to raise_error(Date::Error)
    end
  end
end
