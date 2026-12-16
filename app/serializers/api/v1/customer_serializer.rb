# frozen_string_literal: true

module Api
  module V1
    class CustomerSerializer < BaseSerializer
      attributes :id, :enterprise_id, :first_name, :last_name, :code, :email,
                 :allow_charges, :terms_and_conditions_accepted_at, :customer_type,
                 :enterprise_name, :enterprise_acn, :enterprise_abn, :enterprise_charges_sales_tax

      attribute :tags, &:tag_list

      attribute :billing_address do |object|
        address(object.billing_address)
      end

      attribute :shipping_address do |object|
        address(object.shipping_address)
      end

      attribute :balance, if: proc { |_record, params| params[:balance] }, &:balance_value

      attribute :credit, if: proc { |record, params|
        params[:credit_enterprise_ids]&.include?(record.enterprise_id)
      } do |record|
        record.credit_value.to_f
      end

      belongs_to :enterprise, links: {
        related: ->(object) {
          url_helpers.api_v1_enterprise_url(id: object.enterprise_id)
        }
      }

      def self.address(record)
        AddressSerializer.new(record).serializable_hash.dig(:data, :attributes)
      end
    end
  end
end
