# frozen_string_literal: true

class CreateSpreePaypalRestCheckouts < ActiveRecord::Migration[8.1]
  def change
    create_table :spree_paypal_rest_checkouts do |t|
      t.string :paypal_order_id, null: false
      t.string :capture_id
      t.string :payer_id
      t.string :status

      t.timestamps
    end

    add_index :spree_paypal_rest_checkouts, :paypal_order_id, unique: true
    add_index :spree_paypal_rest_checkouts, :capture_id
  end
end
