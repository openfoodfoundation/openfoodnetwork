# frozen_string_literal: true

# A customer record is created the first time a person orders from a shop.
#
# It's a relationship between a user and an enterprise but for guest orders it
# can also be between an email address and an enterprise.
#
# The main purpose is tagging of customers to access private shops, receive
# discounts et cetera. A customer record is also needed for subscriptions.
class Customer < ApplicationRecord
  include SetUnusedAddressFields

  self.ignored_columns += ['name']

  acts_as_taggable

  searchable_attributes :first_name, :last_name, :email, :code

  # A customer can be the originator of a "balance due" adjustment (see Orders::BalanceDueService).
  # Spree::Adjustment loads originators `with_deleted`, which only soft-deletable models provide.
  scope :with_deleted, -> { all }

  belongs_to :enterprise
  belongs_to :user, class_name: "Spree::User", optional: true
  has_many :orders, class_name: "Spree::Order", dependent: :nullify
  # deletion handled manually in cleanup callback
  has_many :customer_account_transactions, dependent: nil
  before_validation :downcase_email
  before_validation :empty_code
  before_create :associate_user
  # All validations before any mutations to avoid partial cleanup
  before_destroy :validate_destroy
  before_destroy :cleanup_associated_records

  belongs_to :bill_address, class_name: "Spree::Address", optional: true
  alias_method :billing_address, :bill_address
  alias_method :billing_address=, :bill_address=
  accepts_nested_attributes_for :bill_address

  belongs_to :ship_address, class_name: "Spree::Address", optional: true
  alias_method :shipping_address, :ship_address
  alias_method :shipping_address=, :ship_address=
  accepts_nested_attributes_for :ship_address

  enum :customer_type, {
    individual: "individual",
    enterprise: "enterprise"
  },
       default: "individual",
       validate: true

  validates :code, uniqueness: { scope: :enterprise_id, allow_nil: true }
  validates :email, presence: true, 'valid_email_2/email': true,
                    uniqueness: {
                      scope: :enterprise_id,
                      message: I18n.t('validation_msg_is_associated_with_an_exising_customer')
                    }
  validates :customer_type, presence: true
  validates :enterprise_name, presence: true, if: :enterprise?
  validates :enterprise_abn, presence: true, if: :enterprise?

  scope :of, ->(enterprise) { where(enterprise_id: enterprise) }
  scope :managed_by, ->(user) {
    user&.persisted? ? where(user:).or(of(Enterprise.managed_by(user))) : none
  }
  scope :created_manually, -> { where(created_manually: true) }
  scope :visible, -> { where(id: Spree::Order.complete.select(:customer_id)).or(created_manually) }

  attr_accessor :gateway_recurring_payment_client_secret, :gateway_shop_id

  attribute :enterprise_charges_sales_tax, :boolean, default: false

  def full_name
    return enterprise_name if enterprise?

    "#{first_name} #{last_name}".strip
  end

  def credit_balance
    customer_account_transactions.order(:id).last&.balance || 0.00
  end

  # The balances carried over from previous orders that the customer still owes: the debts recorded
  # since their account was last zero or in credit, newest first
  # (see Orders::CustomerCreditService#carry_balance)
  def outstanding_carry_over_transactions
    # COALESCE: when the balance has never been zero or in credit, every transaction counts
    last_settled_id = customer_account_transactions.where(balance: 0..)
      .select(Arel.sql("COALESCE(MAX(id), 0)"))

    customer_account_transactions.includes(payment: :order)
      .where(amount: ...0)
      .where(CustomerAccountTransaction.arel_table[:id].gt(last_settled_id.arel))
      .order(id: :desc)
  end

  def guest?
    return true if user_id.nil?

    false
  end

  private

  def downcase_email
    email&.downcase!
  end

  def empty_code
    self.code = nil if code.blank?
  end

  def associate_user
    self.user = user || Spree::User.find_by(email:)
  end

  def validate_destroy
    balance = credit_balance
    if balance != 0
      key = balance.negative? ? 'has_balance_due' : 'has_outstanding_credit'
      errors.add(:base, I18n.t("admin.customers.destroy.#{key}"))
      throw :abort
    end
    return unless Subscription.where(customer_id: id).not_canceled.any?

    errors.add(:base, I18n.t('admin.customers.destroy.has_associated_subscriptions'))
    throw :abort
  end

  def cleanup_associated_records
    # Single transaction ensures both deletions are atomic
    ActiveRecord::Base.transaction do
      records = Subscription.where(customer_id: id).destroy_all
      unless records.all?(&:destroyed?)
        raise ActiveRecord::RecordNotDestroyed, "Failed to destroy all subscriptions"
      end

      # delete_all through model to bypass readonly? and association proxy
      CustomerAccountTransaction.where(customer_id: id).delete_all
    end
  end
end
