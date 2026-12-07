# frozen_string_literal: true

class CreateEnterpriseRelationshipPermissionHistories < ActiveRecord::Migration[7.2]
  def change
    create_table :enterprise_relationship_permission_histories do |t|
      t.references :parent, null: false,
                            foreign_key: { to_table: :enterprises, on_delete: :cascade }
      t.references :child, null: false,
                           foreign_key: { to_table: :enterprises, on_delete: :cascade }
      t.string :name, null: false
      t.datetime :revoked_at, null: false
      t.timestamps
    end

    add_index :enterprise_relationship_permission_histories,
              [:parent_id, :child_id, :name],
              unique: true, name: "index_er_permission_histories_on_parent_child_name"
  end
end
