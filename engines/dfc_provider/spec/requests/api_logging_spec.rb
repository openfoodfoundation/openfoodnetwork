# frozen_string_literal: true

require_relative "../swagger_helper"

RSpec.describe "DFC API logging", feature: :api_logging do
  include_context "authenticated as platform" do
    let(:access_token) {
      file_fixture("fdc_access_token.jwt").read
    }
  end

  it "records a request halted by missing credentials with no user" do
    login_as nil

    expect { get "/api/dfc/enterprises" }
      .to change { ApiLog.count }.by(1)

    expect(response).to have_http_status(:unauthorized)
    expect(ApiLog.last).to have_attributes(status: 401, user_id: nil, api_client: nil)
  end

  it "records a DFC platform client by client id, with no user" do
    expect {
      post "/api/dfc/events", params: "", headers: { "Authorization" => "Bearer #{access_token}" }
    }.to change { ApiLog.count }.by(1)

    expect(ApiLog.last).to have_attributes(
      path: "/api/dfc/events",
      request_method: "POST",
      user_id: nil,
      api_client: "lf-dev",
    )
  end
end

RSpec.describe "DFC API logging on the public WebID endpoint", feature: :api_logging do
  # A well-formed token from an issuer we don't know about.
  let(:token) {
    JWT.encode({ iss: "https://unknown.example/realm" }, OpenSSL::PKey::RSA.new(2048), "RS256")
  }

  it "serves the WebID and logs the request with no user" do
    expect {
      get "/api/dfc/webid", headers: { "Authorization" => "Bearer #{token}" }
    }.to change { ApiLog.count }.by(1)

    expect(response).to have_http_status(:ok)
    expect(ApiLog.last).to have_attributes(
      path: "/api/dfc/webid", status: 200, user_id: nil, api_client: nil,
    )
  end
end

RSpec.describe "DFC API logging of failures", feature: :api_logging do
  describe "an exception the controller has no rescue_from handler for" do
    before do
      allow_any_instance_of(DfcProvider::WebidsController)
        .to receive(:show).and_raise(RuntimeError, "boom")
    end

    it "logs the request with the status of the exception and re-raises it" do
      expect {
        expect { get "/api/dfc/webid" }.to raise_error(RuntimeError, "boom")
      }.to change { ApiLog.count }.by(1)

      expect(ApiLog.last).to have_attributes(path: "/api/dfc/webid", status: 500)
    end
  end

  describe "an unhandled exception when its status can't be worked out" do
    before do
      allow_any_instance_of(DfcProvider::WebidsController)
        .to receive(:show).and_raise(RuntimeError, "boom")
      # Fail for ApiLogging only: Rails' own exception handling calls this afterwards.
      calls = 0
      allow(ActionDispatch::ExceptionWrapper)
        .to receive(:status_code_for_exception).and_wrap_original do |original, *args|
          calls += 1
          raise StandardError, "nope" if calls == 1

          original.call(*args)
        end
    end

    it "re-raises the original exception, not the logging failure" do
      expect { get "/api/dfc/webid" }.to raise_error(RuntimeError, "boom")

      expect(ApiLog.last).to have_attributes(path: "/api/dfc/webid", status: 500)
    end
  end

  describe "when the log can't be written" do
    before do
      allow(ApiLog).to receive(:create!).and_raise(ActiveRecord::StatementInvalid, "db down")
      allow(Rails.logger).to receive(:error)
    end

    it "serves the request and reports the failure in the Rails log" do
      get "/api/dfc/webid"

      expect(response).to have_http_status(:ok)
      expect(Rails.logger).to have_received(:error)
        .with(/ApiLogging failed to record a request: ActiveRecord::StatementInvalid: db down/)
    end
  end
end
