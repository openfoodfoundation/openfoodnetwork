# frozen_string_literal: true

# List customers without activity since a cutoff date, as CSV.
# The cutoff is 2 years ago by default. The activity is:
#   - the last sign in of the linked user, for customers with a user
#   - the creation of the linked user, if they never signed in
#   - the last completed order, for guest customers (no user)
#
# There's one line per customer, so a person who is a customer of several
# enterprises is listed several times.
#
# Guests without any completed order aren't listed.
#
# ## Usage
#
# Inactive for more than 2 years:
#   rake ofn:inactive_customers
#
# Inactive since before a given date (YYYY-MM-DD):
#   rake "ofn:inactive_customers[2023-06-30]"
namespace :ofn do
  desc "List customers without sign in, or order for guests, since a date (default: 2 years ago)"
  task :inactive_customers, [:cutoff] => :environment do |_task, args|
    cutoff = args[:cutoff].present? ? Date.iso8601(args[:cutoff]).in_time_zone : 2.years.ago
    customers = Customer.joins(:enterprise)
    columns = ["customers.id", "customers.email", "enterprises.id", "enterprises.name",
               "customers.user_id"]

    # Devise stores the latest sign in as current_sign_in_at and the one before as
    # last_sign_in_at. Check both to leave out users who just came back.
    # GREATEST ignores NULL values and is NULL for users who never signed in.
    last_sign_in = "GREATEST(spree_users.last_sign_in_at, spree_users.current_sign_in_at)"
    user_type = "CASE WHEN #{last_sign_in} IS NULL THEN 'never signed in' ELSE 'user' END"
    last_activity = "COALESCE(#{last_sign_in}, spree_users.created_at)"
    users = customers
      .joins(:user)
      .where("#{last_activity} < ?", cutoff)
      .pluck(Arel.sql(user_type), *columns, Arel.sql(last_activity))

    last_order = "MAX(spree_orders.completed_at)"
    guests = customers
      .where(user_id: nil)
      .joins(:orders).merge(Spree::Order.complete)
      .group("customers.id", "enterprises.id")
      .having("#{last_order} < ?", cutoff)
      .pluck(Arel.sql("'guest'"), *columns, Arel.sql(last_order))

    puts CSV.generate_line(["Type", "Customer ID", "Customer email", "Enterprise ID",
                            "Enterprise", "User ID", "Last activity"])
    rows = (users + guests).sort_by { |row| [row.last, row.second] }
    rows.each { |*row, date| puts CSV.generate_line([*row, date.in_time_zone.to_date]) }

    warn "#{rows.size} inactive customers #{rows.map(&:first).tally}"
  end
end
