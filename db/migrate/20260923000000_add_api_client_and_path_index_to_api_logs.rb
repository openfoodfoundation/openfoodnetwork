# frozen_string_literal: true

class AddApiClientAndPathIndexToApiLogs < ActiveRecord::Migration[7.2]
  def change
    # The id of the DFC platform (an ApiUser) making the request, which has no Spree::User record.
    add_column :api_logs, :api_client, :string, limit: 255
    add_index :api_logs, :path
  end
end
