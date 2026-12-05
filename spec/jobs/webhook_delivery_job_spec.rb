# frozen_string_literal: true

RSpec.describe WebhookDeliveryJob do
  subject { WebhookDeliveryJob.new(url, event, data, at:) }
  let(:url) { 'https://test/endpoint' }
  let(:event) { 'order_cycle.opened' }
  let(:at) { 1.second.ago }
  let(:data) {
    {
      order_cycle_id: 123, name: "Order cycle 1", open_at: 1.minute.ago.to_s, tags: ["tag1", "tag2"]
    }
  }

  before do
    stub_request(:post, url)
  end

  it "sends a request to specified url" do
    subject.perform_now
    expect(a_request(:post, url)).to have_been_made.once
  end

  it "delivers a payload" do
    freeze_time do
      expected_body = {
        id: /.+/,
        at: at.to_s,
        event:,
        data:,
      }

      subject.perform_now
      expect(a_request(:post, url).with(body: expected_body)).
        to have_been_made.once
    end
  end

  describe "signature" do
    subject { WebhookDeliveryJob.new(url, event, data, at:, endpoint_ids:) }

    let(:endpoint) {
      create(:user).webhook_endpoints.create!(url:, webhook_type: "order_cycle_opened")
    }
    let(:endpoint_ids) { [endpoint.id] }
    let(:body_json) {
      { id: subject.job_id, event:, at: at.to_s, data: }.to_json
    }

    before do
      # A known id makes the signed payload comparable.
      subject.job_id = "0f1e2d3c-4b5a-6978-8796-a5b4c3d2e1f0"
    end

    it "sends the headers a receiver needs to verify the delivery" do
      timestamp = freeze_time do
        subject.perform_now
        Time.zone.now.to_i
      end
      expected_headers = {
        "webhook-id" => subject.job_id,
        "webhook-timestamp" => timestamp.to_s,
        "webhook-signature" => signature_of(secret: endpoint.secret, timestamp:),
      }

      expect(a_request(:post, url).with(headers: expected_headers)).to have_been_made.once
    end

    it "signs the body that is sent" do
      freeze_time do
        subject.perform_now
      end

      request = nil
      # Capture the request to compare the sent body with the signed body.
      expect(a_request(:post, url).with { |req| request = req }).to have_been_made.once

      expect(request.body).to eq body_json
      expect(header(request, "webhook-signature")).to eq(
        signature_of(secret: endpoint.secret, timestamp: header(request, "webhook-timestamp"))
      )
    end

    context "with two endpoints configured for the same url" do
      let(:other_endpoint) {
        create(:user).webhook_endpoints.create!(url:, webhook_type: "order_cycle_opened")
      }
      let(:endpoint_ids) { [endpoint.id, other_endpoint.id] }

      it "sends a signature for each secret" do
        timestamp = freeze_time do
          subject.perform_now
          Time.zone.now.to_i
        end

        signatures = [
          signature_of(secret: endpoint.secret, timestamp:),
          signature_of(secret: other_endpoint.secret, timestamp:),
        ]

        expect(
          a_request(:post, url).with(headers: { "webhook-signature" => signatures.join(" ") })
        ).to have_been_made.once
      end
    end

    context "with an endpoint which has no secret" do
      before do
        # Endpoints created before signing was introduced have no secret.
        WebhookEndpoint.where(id: endpoint.id).update_all(secret: nil)
      end

      it "sends an unsigned delivery" do
        subject.perform_now

        expect(a_request(:post, url).with { |request| !signed?(request) }).to have_been_made
      end
    end

    def signature_of(secret:, timestamp:)
      # Recomputed here to check the exact string we sign: id.timestamp.body.
      key = Base64.strict_decode64(secret.delete_prefix("whsec_"))
      digest = OpenSSL::HMAC.digest("SHA256", key, "#{subject.job_id}.#{timestamp}.#{body_json}")
      "v1,#{Base64.strict_encode64(digest)}"
    end

    def header(request, name)
      request.headers.find { |key, _value| key.downcase == name }&.last
    end

    def signed?(request)
      request.headers.keys.any? { |header| header.downcase.start_with?("webhook-") }
    end
  end

  describe "requests without an endpoint" do
    it "sends no signature headers" do
      subject.perform_now

      expect(a_request(:post, url).with { |request|
        request.headers.keys.none? { |header| header.downcase.start_with?("webhook-") }
      }).to have_been_made
    end
  end

  # Ensure responses from a local network aren't allowed, to prevent a user
  # seeing a private response or initiating an unauthorised action (SSRF).
  # Currently, we're not doing anything with responses. When we do, we should
  # update this to confirm the response isn't exposed.
  describe "server side request forgery" do
    describe "private addresses" do
      before(:all) do
        # Open port to await connections.
        # Will free port when process ends. Can't free it before.
        TCPServer.new(3001)
      end
      private_addresses = [
        "http://127.0.0.1:3001/all_the_secrets",
        "http://localhost:3001/all_the_secrets",
      ]

      private_addresses.each do |url|
        it "rejects private address #{url}" do
          expect {
            WebhookDeliveryJob.perform_now(url, event, data)
          }.to raise_error(PrivateAddressCheck::PrivateConnectionAttemptedError)
        end
      end
    end

    describe "redirects" do
      it "doesn't follow a redirect" do
        other_url = 'http://localhost/all_the_secrets'

        stub_request(:post, url).
          to_return(status: 302, headers: { 'Location' => other_url })
        stub_request(:any, other_url)

        expect {
          subject.perform_now
        }.to raise_error(StandardError, "302")

        expect(a_request(:any, other_url)).not_to have_been_made
      end
    end
  end

  # Exceptions are considered a job failure, which the job runner
  # (Sidekiq) and/or ActiveJob will handle and retry later.
  describe "failure" do
    it "raises error on server error" do
      stub_request(:post, url).to_return(status: [500, "Internal Server Error"])

      expect{ subject.perform_now }.to raise_error(StandardError, "500")
    end
  end
end
