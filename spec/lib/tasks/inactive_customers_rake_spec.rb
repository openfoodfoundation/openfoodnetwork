# frozen_string_literal: true

RSpec.describe "inactive_customers.rake" do
  let(:header) {
    "Type,Customer ID,Customer email,Enterprise ID,Enterprise,User ID,Last activity\n"
  }
  let(:enterprise) { create(:enterprise, name: "Corner Shop") }

  def create_customer(last_sign_in_at:, current_sign_in_at: last_sign_in_at, **)
    user = create(:user, last_sign_in_at:, current_sign_in_at:, **)
    create(:customer, user:, enterprise:, email: user.email)
  end

  def expect_output(expected, task: "ofn:inactive_customers")
    expect {
      expect { invoke_task task }.to output(expected).to_stdout
    }.to output(/inactive customers/).to_stderr
  end

  it "lists a customer whose user signed in more than 2 years ago" do
    customer = create_customer(
      last_sign_in_at: Time.zone.local(2019, 1, 1, 12),
      current_sign_in_at: Time.zone.local(2020, 1, 1, 12)
    )

    expect_output(
      "#{header}user,#{customer.id},#{customer.email},#{enterprise.id},Corner Shop," \
      "#{customer.user_id},2020-01-01\n"
    )
  end

  it "lists a customer whose user has no current sign in" do
    customer = create_customer(last_sign_in_at: 3.years.ago, current_sign_in_at: nil)

    expect_output(/#{customer.email}/)
  end

  it "ignores a customer whose user signed in recently" do
    create_customer(last_sign_in_at: 1.year.ago)

    expect_output(header)
  end

  it "ignores a customer whose user just came back after more than 2 years" do
    create_customer(last_sign_in_at: 3.years.ago, current_sign_in_at: 1.day.ago)

    expect_output(header)
  end

  it "lists a customer whose user never signed in and was created more than 2 years ago" do
    customer = create_customer(last_sign_in_at: nil,
                               created_at: Time.zone.local(2020, 1, 1, 12))

    expect_output(
      "#{header}never signed in,#{customer.id},#{customer.email},#{enterprise.id},Corner Shop," \
      "#{customer.user_id},2020-01-01\n"
    )
  end

  it "ignores a customer whose user was created long ago but signed in recently" do
    create_customer(last_sign_in_at: 1.year.ago, created_at: 3.years.ago)

    expect_output(header)
  end

  it "ignores a customer whose user never signed in but was created recently" do
    create_customer(last_sign_in_at: nil, created_at: 1.year.ago)

    expect_output(header)
  end

  context "with a guest customer" do
    let(:guest) { create(:customer, user: nil, enterprise:) }

    def create_order(completed_at)
      create(:order, user: nil, customer: guest, email: guest.email, completed_at:)
    end

    it "lists a guest once, with their most recent order" do
      create_order(Time.zone.local(2019, 1, 1, 12))
      create_order(Time.zone.local(2020, 1, 1, 12))

      expect_output(
        "#{header}guest,#{guest.id},#{guest.email},#{enterprise.id},Corner Shop,,2020-01-01\n"
      )
    end

    it "ignores a guest with both old and recent orders" do
      create_order(3.years.ago)
      create_order(1.year.ago)

      expect_output(header)
    end

    it "doesn't count an abandoned cart as activity" do
      create_order(3.years.ago)
      create_order(nil)

      expect_output(/#{guest.email}/)
    end

    it "ignores a guest without completed orders" do
      create_order(nil)

      expect_output(header)
    end
  end

  it "sorts users and guests by last activity" do
    recent = create_customer(last_sign_in_at: 3.years.ago)
    guest = create(:customer, user: nil, enterprise:)
    create(:order, user: nil, customer: guest, email: guest.email, completed_at: 4.years.ago)
    oldest = create_customer(last_sign_in_at: 5.years.ago)

    expect_output(/#{oldest.email}.*#{guest.email}.*#{recent.email}/m)
  end

  context "with a cutoff date" do
    it "lists only customers without activity since the given date" do
      before = Time.zone.local(2020, 6, 29, 12)
      after = Time.zone.local(2020, 6, 30, 12)
      user = create_customer(last_sign_in_at: before)
      create_customer(last_sign_in_at: after)
      guest, active_guest = create_list(:customer, 2, user: nil, enterprise:)
      create(:order, user: nil, customer: guest, completed_at: before)
      create(:order, user: nil, customer: active_guest, completed_at: after)

      expect_output(
        "#{header}" \
        "user,#{user.id},#{user.email},#{enterprise.id},Corner Shop,#{user.user_id},2020-06-29\n" \
        "guest,#{guest.id},#{guest.email},#{enterprise.id},Corner Shop,,2020-06-29\n",
        task: "ofn:inactive_customers[2020-06-30]"
      )
    end

    it "applies the date to the creation of users who never signed in" do
      customer = create_customer(last_sign_in_at: nil,
                                 created_at: Time.zone.local(2020, 6, 29, 12))
      create_customer(last_sign_in_at: nil, created_at: Time.zone.local(2020, 6, 30, 12))

      expect_output(
        "#{header}never signed in,#{customer.id},#{customer.email},#{enterprise.id}," \
        "Corner Shop,#{customer.user_id},2020-06-29\n",
        task: "ofn:inactive_customers[2020-06-30]"
      )
    end

    it "accepts a date more recent than 2 years ago" do
      customer = create_customer(last_sign_in_at: 1.year.ago)

      expect_output(/#{customer.email}/,
                    task: "ofn:inactive_customers[#{1.month.ago.to_date}]")
    end

    it "rejects an invalid date" do
      expect { invoke_task "ofn:inactive_customers[30/06/2020]" }.to raise_error(Date::Error)
    end
  end
end
