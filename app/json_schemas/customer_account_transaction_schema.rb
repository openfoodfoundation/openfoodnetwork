# frozen_string_literal: true

class CustomerAccountTransactionSchema < JsonApiSchema
  def self.object_name
    "customer_account_transaction"
  end

  def self.attributes
    {
      id: { type: :integer, example: 1 },
      customer_id: { type: :integer, example: 10 },
      amount: { type: :string, example: "10.5" },
      currency: { type: :string, example: "AUD" },
      description: { type: :string, nullable: true, example: "Payment processed by POS" },
      balance: { type: :string, example: "10.5" },
    }
  end

  def self.required_attributes
    [:customer_id, :amount]
  end

  def self.writable_attributes
    attributes.except(:id, :balance, :currency).merge(
      amount: { oneOf: [{ type: :string }, { type: :number }], example: "10.50" }
    )
  end

  def self.relationships
    [:customer]
  end
end
