# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Customer credit history", swagger_doc: "v1.yaml" do
  let(:enterprise) { create(:enterprise) }
  let(:customer) { create(:customer, enterprise:) }
  let(:customer_id) { customer.id }
  let(:user) { enterprise.owner }

  before { login_as user if user }

  path "/api/v1/customers/{customer_id}/customer_account_transactions" do
    get "List a customer's credit transactions" do
      tags "Customer account transaction"
      produces "application/json"
      security [{ api_key_header: [] }, { api_key_param: [] }, { session: [] }]
      description <<~TEXT
        Only managers of the customer's enterprise can read this ledger. Transactions are
        listed newest first. Each balance is the credit remaining just after that transaction.
        The ledger is append-only. To correct a mistake, add a new transaction for the
        difference. Existing entries cannot be edited or deleted.
      TEXT

      parameter name: :customer_id, in: :path, required: true, schema: { type: :integer }
      parameter name: :page, in: :query, required: false,
                schema: { type: :integer, minimum: 1, default: 1 }
      parameter name: :per_page, in: :query, required: false,
                schema: { type: :integer, minimum: 1, maximum: JsonApiPagination::MAX_PER_PAGE,
                          default: JsonApiPagination::DEFAULT_PER_PAGE }

      response "200", "Customer credit history" do
        schema '$ref': "#/components/schemas/customer_account_transactions_collection"

        context "with a credit and a correction" do
          let!(:credit) { create(:customer_account_transaction, customer:, amount: 10.25) }
          let!(:correction) do
            create(
              :customer_account_transaction,
              customer:, amount: -3.12, description: "Correction", created_at: credit.created_at
            )
          end

          before do
            create(:customer_account_transaction, customer: create(:customer, enterprise:))
          end

          run_test! "returns only this customer's transactions with their running balances" do
            expect(json_response[:data].pluck(:id)).to eq [correction.id.to_s, credit.id.to_s]
            expect(json_response[:data].first[:attributes]).to include(
              id: correction.id, customer_id: customer.id, amount: "-3.12", currency: "AUD",
              description: "Correction", balance: "7.13"
            )
            expect(json_response[:data].last[:attributes][:balance]).to eq "10.25"
          end

          context "when a POS follows the next page link" do
            let(:user) { nil }
            let(:per_page) { 1 }
            let(:api_token) { SecureRandom.hex(24) }
            let(:'X-Api-Token') { api_token }

            before { enterprise.owner.update!(spree_api_key: api_token) }

            run_test! "paginates the customer's ledger in posting order" do
              expect(json_response[:meta][:pagination]).to include(
                results: 2, pages: 2, page: 1, per_page: 1
              )
              expect(json_response[:data].pluck(:id)).to eq [correction.id.to_s]
              expect(json_response[:links][:prev]).to be_nil

              get json_response[:links][:next], headers: { "X-Api-Token" => api_token }

              expect(response).to have_http_status(:ok)
              expect(json_response[:data].pluck(:id)).to eq [credit.id.to_s]
              expect(json_response[:links][:next]).to be_nil
            end
          end
        end

        context "as a manager who does not own the enterprise" do
          let(:user) { create(:user) }

          before { EnterpriseRole.create!(user:, enterprise:) }

          run_test! "returns an empty ledger for a new customer" do
            expect(json_response[:data]).to eq []
            expect(json_response[:meta][:pagination][:results]).to eq 0
          end
        end
      end

      response "401", "Not authorized to read this customer's ledger" do
        schema '$ref': "#/components/schemas/error_response"

        context "as a guest" do
          let(:user) { nil }

          run_test!
        end

        context "as the customer" do
          let(:user) { customer.user }

          run_test!
        end

        context "as an unrelated manager" do
          let(:user) { create(:enterprise).owner }

          run_test!
        end

        context "as a manager who shops at another enterprise" do
          let(:customer) { create(:customer, enterprise: create(:enterprise), user:) }

          run_test!
        end
      end

      response "404", "Customer not found" do
        let(:customer_id) { -1 }
        schema '$ref': "#/components/schemas/error_response"

        run_test!
      end

      response "422", "Invalid page" do
        let(:page) { 0 }
        schema '$ref': "#/components/schemas/error_response"

        run_test!
      end
    end
  end
end
