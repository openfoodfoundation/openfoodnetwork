# frozen_string_literal: true

class DropTableStockMovements < ActiveRecord::Migration[8.1]
  def change
    drop_table "spree_stock_movements", id: :serial, force: :cascade do |t|
      t.integer "stock_item_id", null: false
      t.integer "quantity", default: 0, null: false
      t.string "action", limit: 255
      t.datetime "created_at", precision: nil, null: false
      t.datetime "updated_at", precision: nil, null: false
      t.integer "originator_id"
      t.string "originator_type", limit: 255
      t.index ["stock_item_id"], name: "index_spree_stock_movements_on_stock_item_id"
    end
  end
end
