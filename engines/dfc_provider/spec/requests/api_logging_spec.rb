# frozen_string_literal: true

require_relative "../swagger_helper"

RSpec.describe "DFC API logging", feature: :api_logging do
  include_context "authenticated as platform" do
    let(:access_token) {
      file_fixture("fdc_access_token.jwt").read
    }
  end

  it "records a DFC platform client by client id, with no user" do
    post "/api/dfc/events", params: "", headers: { "Authorization" => "Bearer #{access_token}" }

    expect(ApiLog.last).to have_attributes(
      path: "/api/dfc/events",
      request_method: "POST",
      user_id: nil,
      api_client: be_present,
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
