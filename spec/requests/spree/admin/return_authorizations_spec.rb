# frozen_string_literal: true

RSpec.describe Spree::Admin::ReturnAuthorizationsController do
  let(:admin) { create(:admin_user) }
  let(:order) { create(:shipped_order, distributor: create(:distributor_enterprise)) }
  let(:variant) { order.shipments.first.inventory_units.first.variant }
  let(:return_authorization) { create(:return_authorization, order:, state: 'authorized') }

  before { sign_in admin }

  it "warns the admin when a returned product has been deleted" do
    variant.product.destroy

    get "/admin/orders/#{order.number}/return_authorizations/#{return_authorization.id}/edit"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("This product has been deleted and cannot be restocked")
  end

  it "does not warn when all returned products still exist" do
    get "/admin/orders/#{order.number}/return_authorizations/#{return_authorization.id}/edit"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("This product has been deleted and cannot be restocked")
  end

  it "receives a return of a deleted product without error" do
    variant.product.destroy
    return_authorization.add_variant(variant.id, 1)

    put "/admin/orders/#{order.number}/return_authorizations/" \
        "#{return_authorization.id}/fire?e=receive"

    expect(return_authorization.reload.state).to eq "received"
    expect(flash[:success]).to eq "Return authorization updated"
    expect(response).to redirect_to admin_dashboard_path
    expect(order.all_adjustments.where(originator: return_authorization).sum(:amount)).to eq(-100)
  end
end
