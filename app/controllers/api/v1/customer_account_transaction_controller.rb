# frozen_string_literal: true

module Api
  module V1
    class CustomerAccountTransactionController < Api::V1::BaseController
      def index
        authorize! :index, CustomerAccountTransaction

        customer = Customer.find(params[:customer_id])
        # The admin ledger uses the same enterprise permission for viewing and adding credit.
        authorize! :create_customer_account_transaction, customer

        transactions = customer.customer_account_transactions.order(id: :desc)
        @pagy, transactions = pagy(transactions, **pagy_options)

        render json: Api::V1::CustomerAccountTransactionSerializer.new(
          transactions, pagination_options
        )
      end

      def create
        authorize! :create, CustomerAccountTransaction

        customer = Customer.find(customer_account_transaction_params[:customer_id])
        authorize! :create_customer_account_transaction, customer

        default_params = {
          currency: CurrentConfig.get(:currency), created_by: current_api_user
        }
        parameters = default_params.merge(customer_account_transaction_params).merge(description: )
        transaction = CustomerAccountTransaction.new(parameters)

        if transaction.save
          render json: Api::V1::CustomerAccountTransactionSerializer.new(transaction),
                 status: :created
        else
          invalid_resource! transaction
        end
      end

      private

      def customer_account_transaction_params
        params.require(:customer_account_transaction).permit(:customer_id, :amount, :description)
      end

      def description
        raw_description = customer_account_transaction_params[:description]
        I18n.t(".api_customer_credit", description: raw_description)
      end
    end
  end
end
