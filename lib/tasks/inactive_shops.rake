# frozen_string_literal: true

# List shops whose most recent completed order is older than a cutoff date, as CSV.
# The cutoff is 2 years ago by default.
#
# An order counts as activity for:
#   - the suppliers of its items: order -> line items -> variant -> enterprise
#   - the hub which distributed it: order -> distributor
#
# Shops which never had a completed order are listed, with an empty last order, if they
# were created before the cutoff date.
#
# ## Usage
#
# Inactive for more than 2 years:
#   rake ofn:inactive_shops
#
# Inactive since before a given date (YYYY-MM-DD):
#   rake "ofn:inactive_shops[2023-06-30]"
namespace :ofn do
  desc "List shops without completed orders since a date (default: 2 years ago)"
  task :inactive_shops, [:cutoff] => :environment do |_task, args|
    cutoff = args[:cutoff].present? ? Date.iso8601(args[:cutoff]).in_time_zone : 2.years.ago
    orders = Spree::Order.complete

    # Plain SQL join avoids the default scope of variants. Orders of deleted variants count too.
    supplied = orders
      .joins(:line_items)
      .joins("INNER JOIN spree_variants ON spree_variants.id = spree_line_items.variant_id")
      .reorder(nil)
      .select("spree_variants.enterprise_id, spree_orders.completed_at")
    distributed = orders.select("spree_orders.distributor_id, spree_orders.completed_at")

    last_order = "MAX(shop_orders.completed_at)"
    last_activity = "COALESCE(#{last_order}, enterprises.created_at)"

    rows = Enterprise
      .joins("LEFT JOIN (#{supplied.to_sql} UNION ALL #{distributed.to_sql}) " \
             "AS shop_orders ON shop_orders.enterprise_id = enterprises.id")
      .group("enterprises.id")
      .having("#{last_activity} < ?", cutoff)
      .order(Arel.sql(last_activity), "enterprises.id")
      .pluck("enterprises.id", "enterprises.name", "enterprises.created_at", Arel.sql(last_order))

    puts CSV.generate_line(["Enterprise ID", "Name", "Created", "Last order"])
    rows.each do |id, name, *dates|
      puts CSV.generate_line([id, name, *dates.map { |date| date&.in_time_zone&.to_date }])
    end

    warn "#{rows.size} inactive shops"
  end
end
