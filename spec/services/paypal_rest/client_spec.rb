# frozen_string_literal: true

RSpec.describe PaypalRest::Client do
  subject(:client) {
    described_class.new(client_id: 'id', client_secret: 'secret', environment: 'sandbox')
  }

  let(:sdk) { instance_double(PaypalServerSdk::Client) }
  let(:request_failed) {
    "We couldn't complete the PayPal payment. Please try again or choose another payment method."
  }
  let(:orders) { instance_double(PaypalServerSdk::OrdersController) }
  # Shape of a real Orders v2 error: https://developer.paypal.com/api/rest/responses/
  let(:declined) { "The instrument presented was either declined by the processor or bank." }
  let(:sdk_response) {
    Struct.new(:status_code, :raw_body, :reason_phrase).new(
      422,
      {
        name: "UNPROCESSABLE_ENTITY",
        details: [{ issue: "INSTRUMENT_DECLINED", description: declined }],
        message: "The requested action could not be performed, semantically incorrect, " \
                 "or failed business validation.",
        debug_id: "f5e1b2c3d4a5b",
      }.to_json,
      'Unprocessable Entity'
    )
  }
  let(:sdk_exception) {
    PaypalServerSdk::APIException.new('Unprocessable Entity', sdk_response)
  }

  before do
    allow(PaypalServerSdk::Client).to receive(:new).and_return(sdk)
    allow(sdk).to receive(:orders).and_return(orders)
  end

  describe "#initialize" do
    it "verifies PayPal with the system's CA certificates" do
      allow(PaypalServerSdk::Client).to receive(:new).and_call_original
      connection = PaypalServerSdk::Client.new.config.http_client.connection

      expect(connection.ssl.ca_file).to be_nil
      expect(connection.ssl.verify).to be true
    end

    it "selects the production environment for live servers" do
      expect(PaypalServerSdk::Client).to receive(:new).with(
        timeout: 20,
        max_retries: 1,
        retry_methods: %i[get post],
        client_credentials_auth_credentials: an_instance_of(
          PaypalServerSdk::ClientCredentialsAuthCredentials
        ),
        environment: PaypalServerSdk::Environment::PRODUCTION
      ).and_return(sdk)

      described_class.new(client_id: 'id', client_secret: 'secret', environment: 'live')
    end
  end

  describe "missing credentials" do
    it "fails API calls when the client ID is missing" do
      missing_client = described_class.new(
        client_id: nil, client_secret: 'secret', environment: 'sandbox'
      )

      result = missing_client.create_order(:order_request)

      expect(result).to be_failure
      expect(result.error_message).to eq(request_failed)
    end

    it "fails API calls when the client secret is missing" do
      missing_client = described_class.new(
        client_id: 'id', client_secret: '', environment: 'sandbox'
      )

      result = missing_client.create_order(:order_request)

      expect(result).to be_failure
      expect(result.error_message).to eq(request_failed)
    end
  end

  describe "#create_order" do
    let(:approval_link) {
      instance_double(PaypalServerSdk::LinkDescription, rel: 'approve',
                                                        href: 'https://paypal.example/approve')
    }
    let(:order) {
      instance_double(PaypalServerSdk::Order, id: 'ORDER-1', status: 'CREATED',
                                              links: [approval_link])
    }
    let(:response) {
      instance_double(PaypalServerSdk::ApiResponse, success?: true, data: order, errors: nil)
    }

    it "returns the order ID and approval URL" do
      expect(orders).to receive(:create_order)
        .with({ 'body' => :order_request, 'paypal_request_id' => 'req-1' })
        .and_return(response)

      result = client.create_order(:order_request, request_id: 'req-1')

      expect(result).to be_success
      expect(result).to have_attributes(
        order_id: 'ORDER-1', approval_url: 'https://paypal.example/approve', status: 'CREATED'
      )
    end

    it "fails when PayPal returns no order ID" do
      allow(order).to receive(:id).and_return(nil)
      allow(orders).to receive(:create_order).and_return(response)

      expect(client.create_order(:order_request)).to be_failure
    end

    it "fails when PayPal provides no approval link" do
      allow(order).to receive(:links).and_return([])
      allow(orders).to receive(:create_order).and_return(response)
      expect(Rails.logger).to receive(:warn).with(
        "PaypalRest: PayPal did not return an approval URL"
      )

      result = client.create_order(:order_request)

      expect(result).to be_failure
      expect(result.error_message).to eq(request_failed)
    end

    it "converts Faraday connection failures into failures" do
      allow(orders).to receive(:create_order)
        .and_raise(Faraday::ConnectionFailed, 'connection refused')

      result = client.create_order(:order_request)

      expect(result).to be_failure
      expect(result.error_message).to eq(request_failed)
    end

    it "converts authentication validation errors into failures" do
      allow(orders).to receive(:create_order).and_raise(
        CoreLibrary::AuthValidationException,
        '[ClientCredentialsAuth: OAuthToken is undefined or expired.]'
      )

      result = client.create_order(:order_request)

      expect(result).to be_failure
      expect(result.error_message).to eq(request_failed)
    end

    it "handles Faraday errors carrying a response object" do
      response = Faraday::Response.new
      error = Faraday::ParsingError.new('unexpected token', response)
      allow(orders).to receive(:create_order).and_raise(error)

      result = client.create_order(:order_request)

      expect(result).to be_failure
      expect(result.error_message).to eq(request_failed)
    end
  end

  describe "#order_amount" do
    let(:amount) { PaypalServerSdk::Money.new(value: '10.00', currency_code: 'AUD') }
    let(:purchase_unit) { instance_double(PaypalServerSdk::PurchaseUnit, amount:) }
    let(:order) { instance_double(PaypalServerSdk::Order, purchase_units: [purchase_unit]) }
    let(:response) {
      instance_double(PaypalServerSdk::ApiResponse, success?: true, data: order, errors: nil)
    }

    it "returns the approved amount and currency" do
      expect(orders).to receive(:get_order)
        .with({ 'id' => 'ORDER-1' })
        .and_return(response)

      result = client.order_amount('ORDER-1')

      expect(result).to be_success
      expect(result).to have_attributes(amount: '10.00', currency_code: 'AUD')
    end

    it "fails when PayPal returns no amount" do
      allow(order).to receive(:purchase_units).and_return([])
      allow(orders).to receive(:get_order).and_return(response)

      result = client.order_amount('ORDER-1')

      expect(result).to be_failure
      expect(result.error_message).to eq(request_failed)
    end

    it "converts SDK exceptions into failures" do
      allow(orders).to receive(:get_order).and_raise(sdk_exception)

      expect(client.order_amount('ORDER-1').error_message).to eq(declined)
    end

    it "converts Faraday timeouts into failures" do
      allow(orders).to receive(:get_order).and_raise(Faraday::TimeoutError, 'execution expired')

      expect(client.order_amount('ORDER-1').error_message).to eq(request_failed)
    end
  end

  describe "#capture_order" do
    let(:capture) { instance_double(PaypalServerSdk::CapturedPayment, id: 'CAPTURE-1', status: 'COMPLETED') }
    let(:capture_payments) {
      instance_double(PaypalServerSdk::PaymentCollection, captures: [capture])
    }
    let(:payer) { instance_double(PaypalServerSdk::Payer, payer_id: 'PAYER-1') }
    let(:purchase_unit) { instance_double(PaypalServerSdk::PurchaseUnit, payments: capture_payments) }
    let(:order) {
      instance_double(PaypalServerSdk::Order, id: 'ORDER-1', payer: payer,
                                              purchase_units: [purchase_unit])
    }
    let(:response) {
      instance_double(PaypalServerSdk::ApiResponse, success?: true, data: order, errors: nil)
    }

    it "returns the capture and payer details" do
      expect(orders).to receive(:capture_order)
        .with({ 'id' => 'ORDER-1', 'body' => {}, 'paypal_request_id' => 'req-2' })
        .and_return(response)

      result = client.capture_order('ORDER-1', request_id: 'req-2')

      expect(result).to be_success
      expect(result).to have_attributes(
        order_id: 'ORDER-1', capture_id: 'CAPTURE-1', payer_id: 'PAYER-1', status: 'COMPLETED'
      )
    end

    it "accepts a pending capture and keeps its status" do
      allow(capture).to receive(:status).and_return('PENDING')
      allow(orders).to receive(:capture_order).and_return(response)

      result = client.capture_order('ORDER-1', request_id: 'req-2')

      expect(result).to be_success
      expect(result).to have_attributes(capture_id: 'CAPTURE-1', status: 'PENDING')
    end

    it "fails when the capture is declined" do
      allow(capture).to receive(:status).and_return('DECLINED')
      allow(orders).to receive(:capture_order).and_return(response)
      expect(Rails.logger).to receive(:warn).with("PaypalRest: PayPal capture status: DECLINED")

      result = client.capture_order('ORDER-1', request_id: 'req-2')

      expect(result).to be_failure
      expect(result.error_message).to eq(
        "PayPal declined this payment. Please choose another payment method."
      )
    end

    it "fails when PayPal returns no capture ID" do
      allow(capture).to receive(:id).and_return(nil)
      allow(orders).to receive(:capture_order).and_return(response)

      expect(client.capture_order('ORDER-1', request_id: 'req-2')).to be_failure
    end

    it "converts SDK exceptions into failures" do
      allow(orders).to receive(:capture_order).and_raise(sdk_exception)

      expect(client.capture_order('ORDER-1', request_id: 'req-2').error_message).to eq(declined)
    end

    it "converts socket timeouts into failures" do
      allow(orders).to receive(:capture_order).and_raise(Net::OpenTimeout, 'open timed out')

      result = client.capture_order('ORDER-1', request_id: 'req-2')

      expect(result.error_message).to eq(request_failed)
    end

    it "retries once after a capture timeout with the same request ID", :aggregate_failures do
      allow(PaypalServerSdk::Client).to receive(:new).and_call_original
      stub_request(:post, "https://api-m.sandbox.paypal.com/v1/oauth2/token").to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: { access_token: "token-1", token_type: "Bearer", expires_in: 3600 }.to_json
      )
      capture_stub = stub_request(
        :post, "https://api-m.sandbox.paypal.com/v2/checkout/orders/ORDER-1/capture"
      ).with(headers: { "PayPal-Request-Id" => "ofn-capture-ORDER-1" }).to_timeout.then.to_return(
        status: 201,
        headers: { "Content-Type" => "application/json" },
        body: {
          id: "ORDER-1",
          status: "COMPLETED",
          payer: { payer_id: "PAYER-1" },
          purchase_units: [
            { payments: { captures: [{ id: "CAPTURE-1", status: "COMPLETED" }] } }
          ],
        }.to_json
      )

      result = client.capture_order("ORDER-1", request_id: "ofn-capture-ORDER-1")

      expect(result).to be_success
      expect(result).to have_attributes(
        capture_id: "CAPTURE-1", payer_id: "PAYER-1", status: "COMPLETED"
      )
      expect(capture_stub).to have_been_requested.twice
    end
  end

  describe "error responses" do
    it "uses the SDK error messages" do
      error = instance_double(PaypalServerSdk::ErrorDetails, to_s: 'Invalid request',
                                                             description: nil)
      response = instance_double(PaypalServerSdk::ApiResponse, success?: false,
                                                               errors: [error], data: nil)
      allow(orders).to receive(:create_order).and_return(response)

      result = client.create_order(:order_request)

      expect(result).to be_failure
      expect(result.error_message).to eq('Invalid request')
    end

    it "prefers the human-readable SDK error description" do
      error = instance_double(PaypalServerSdk::ErrorDetails,
                              description: 'Order amount does not match', to_s: '#<Error ...>')
      response = instance_double(PaypalServerSdk::ApiResponse, success?: false,
                                                               errors: [error], data: nil)
      allow(orders).to receive(:create_order).and_return(response)

      result = client.create_order(:order_request)

      expect(result.error_message).to eq('Order amount does not match')
    end

    it "falls back to the top-level message when no detail is given" do
      error_body = Struct.new(:status_code, :raw_body, :reason_phrase).
        new(400, { name: 'INVALID_REQUEST', message: 'Invalid request' }.to_json, 'Bad Request')
      exception = PaypalServerSdk::APIException.new('bad request', error_body)
      allow(orders).to receive(:get_order).and_raise(exception)

      result = client.order_amount('ORDER-1')

      expect(result.error_message).to eq('Invalid request')
    end

    it "falls back to the response data message when there are no errors" do
      data = Struct.new(:message).new('Payment declined')
      response = instance_double(PaypalServerSdk::ApiResponse, success?: false,
                                                               errors: nil, data:)
      allow(orders).to receive(:create_order).and_return(response)

      result = client.create_order(:order_request)

      expect(result.error_message).to eq('Payment declined')
    end

    it "falls back to the reason phrase when the error body is malformed" do
      bad_response = Struct.new(:status_code, :raw_body, :reason_phrase).
        new(400, 'not json', 'Bad Request')
      exception = PaypalServerSdk::APIException.new('bad request', bad_response)
      allow(orders).to receive(:get_order).and_raise(exception)

      expect(Rails.logger).to receive(:warn).with("PaypalRest: Bad Request")

      result = client.order_amount('ORDER-1')

      expect(result.error_message).to eq(request_failed)
    end
  end
end
