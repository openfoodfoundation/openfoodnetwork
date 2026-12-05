# frozen_string_literal: true

RSpec.describe WebhookUrlsService do
  subject { described_class.for_coordinator(coordinator, webhook_type: "payment_status_changed") }

  let(:coordinator) { create(:enterprise) }

  it "returns nothing when no endpoint is configured" do
    expect(subject).to eq({})
  end

  it "returns the endpoints of the coordinator owner" do
    endpoint = coordinator.owner.webhook_endpoints.payment_status.create!(url: "http://owner.url")

    expect(subject).to eq("http://owner.url" => [endpoint.id])
  end

  it "returns the endpoints of the coordinator managers" do
    manager = create(:user)
    coordinator.users << manager
    endpoint = manager.webhook_endpoints.payment_status.create!(url: "http://manager.url")

    expect(subject).to eq("http://manager.url" => [endpoint.id])
  end

  it "returns one url with the ids of every endpoint configured for it" do
    manager = create(:user)
    coordinator.users << manager
    owner_endpoint = coordinator.owner.webhook_endpoints.payment_status.create!(
      url: "http://shared.url"
    )
    manager_endpoint = manager.webhook_endpoints.payment_status.create!(url: "http://shared.url")

    expect(subject).to eq("http://shared.url" => [owner_endpoint.id, manager_endpoint.id])
  end

  it "returns the id of every endpoint configured for the same url" do
    owner = coordinator.owner
    first_endpoint = owner.webhook_endpoints.payment_status.create!(url: "http://owner.url")
    second_endpoint = owner.webhook_endpoints.payment_status.create!(url: "http://owner.url")

    expect(subject.keys).to eq ["http://owner.url"]
    expect(subject["http://owner.url"]).to contain_exactly(first_endpoint.id, second_endpoint.id)
  end

  it "ignores endpoints configured for another webhook type" do
    coordinator.owner.webhook_endpoints.order_cycle_opened.create!(url: "http://order.cycle.url")

    expect(subject).to eq({})
  end

  it "ignores endpoints of people who don't manage this coordinator" do
    other_enterprise = create(:enterprise)
    other_manager = create(:user)
    other_enterprise.users << other_manager

    other_enterprise.owner.webhook_endpoints.payment_status.create!(url: "http://other.owner.url")
    other_manager.webhook_endpoints.payment_status.create!(url: "http://other.manager.url")
    create(:user).webhook_endpoints.payment_status.create!(url: "http://stranger.url")

    expect(subject).to eq({})
  end

  context "for the order balance due webhook type" do
    subject { described_class.for_coordinator(coordinator, webhook_type: "order_balance_due") }

    it "returns the endpoints of the coordinator owner and managers" do
      manager = create(:user)
      coordinator.users << manager
      owner_endpoint = coordinator.owner.webhook_endpoints.order_balance_due.create!(
        url: "http://owner.url"
      )
      manager_endpoint = manager.webhook_endpoints.order_balance_due.create!(
        url: "http://manager.url"
      )

      expect(subject).to eq(
        "http://owner.url" => [owner_endpoint.id],
        "http://manager.url" => [manager_endpoint.id],
      )
    end

    it "ignores endpoints of people who don't manage this coordinator" do
      other_enterprise = create(:enterprise)
      other_enterprise.owner.webhook_endpoints.order_balance_due.create!(url: "http://other.url")

      expect(subject).to eq({})
    end
  end
end
