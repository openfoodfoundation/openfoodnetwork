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
