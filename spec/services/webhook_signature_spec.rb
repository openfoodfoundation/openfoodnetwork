# frozen_string_literal: true

RSpec.describe WebhookSignature do
  it "generates the signature of the reference payload" do
    # Test vector from the Standard Webhooks specification's libraries.
    signature = described_class.generate(
      secret: "whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw",
      id: "msg_p5jXN8AQM9LWM0D4loKWxJek",
      timestamp: 1_614_265_330,
      body: '{"test": 2432232314}',
    )

    expect(signature).to eq "v1,g0hM9SsE+OTPJTGt/tmIKtSyZlE3uFJELVlNIOLJ1OE="
  end
end
