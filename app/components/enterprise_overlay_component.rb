# frozen_string_literal: true

# About an enterprise, for shoppers: what it does, how to contact it and where to shop.
#
# Replaces the AngularJS enterprise modal (EnterpriseModal, enterprise_modal.html.haml) on the
# product page and in the shop's product list with product pages, which fetch it from
# EnterprisesController#overlay. The rest of the shopfront still uses the AngularJS modal.
#
# Links to another shop ask before they empty a cart that has items in it. The shop then
# empties it, see EnterprisesController#reset_order.
class EnterpriseOverlayComponent < ModalComponent
  def initialize(enterprise:, cart_shop: nil, cart_empty: true, embedded: false)
    super(id: "enterprise-overlay-#{enterprise.id}", instant: true, close_button: false,
          modal_class: "enterprise-overlay")

    @enterprise = enterprise
    @cart_shop = cart_shop
    @cart_empty = cart_empty
    @embedded = embedded
  end

  private

  attr_reader :enterprise

  delegate :name, :phone, :whatsapp_phone, :whatsapp_url, :twitter, :instagram,
           to: :enterprise

  def heading_id
    "#{@id}-name"
  end

  def address
    enterprise.address&.address_part2
  end

  def promo_image_url
    enterprise.promo_image_url(:large)
  end

  def logo_url
    enterprise.logo_url(:medium)
  end

  # Sanitised when saved already, see Enterprise#long_description=.
  def long_description
    helpers.sanitize(enterprise.long_description.presence)
  end

  # What a producer grows or makes. Shops only list what they sell.
  def supplied_taxons
    return [] unless enterprise.is_primary_producer

    enterprise.supplied_taxons
  end

  def supplied_properties
    return [] unless enterprise.is_primary_producer

    enterprise.supplied_properties
  end

  def contact?
    [enterprise.email_address, website, phone, whatsapp_phone].any?(&:present?)
  end

  # Shown backwards and turned around when clicked, so that bots don't find it.
  def reversed_email_address
    enterprise.email_address.to_s.reverse.presence
  end

  def website
    without_scheme(enterprise.website)
  end

  def facebook
    without_scheme(enterprise.facebook)
  end

  def linkedin
    without_scheme(enterprise.linkedin)
  end

  def follow?
    [twitter, facebook, linkedin, instagram].any?(&:present?)
  end

  def social_label(network)
    t("components.enterprise_overlay.follow_on", name:, network:)
  end

  def shop_heading
    if @cart_shop && @cart_shop != enterprise
      t("components.enterprise_overlay.change_shop")
    else
      t("components.enterprise_overlay.shop_now")
    end
  end

  # The shops selling this producer's products, open ones first. A producer selling its own
  # products has its own shop link already.
  def other_shops
    return [] unless enterprise.is_primary_producer

    shops = enterprise.distributors.not_hidden.where.not(id: enterprise.id).includes(:address)
    shops.partition { |shop| open?(shop) }.flatten
  end

  # Like "Pickup, Delivery"
  def delivery_options
    @delivery_options ||= [
      (t(:hubs_pickup) if enterprise.offers_pickup?),
      (t(:hubs_delivery) if enterprise.offers_delivery?),
    ].compact
  end

  # Like "Green Grocer (Open) 3000, Melbourne"
  def shop_link(shop)
    url = "#{helpers.main_app.enterprise_shop_path(shop)}#/shop_panel"
    state = open?(shop) ? t(:maps_open) : t(:maps_closed)

    link_to(url, class: "enterprise-overlay-shop-link", **shop_link_options(shop)) do
      [shop.name, "(#{state})", shop.address&.address_part2].compact.join(" ")
    end
  end

  def shop_link_options(shop)
    options = {}
    options[:target] = "_blank" if @embedded
    options[:data] = { confirm: t(:confirm_hub_change) } if cart_needs_emptying?(shop)
    options
  end

  def open?(shop)
    @open ||= {}
    @open.fetch(shop.id) { @open[shop.id] = shop.open_for_shopping? }
  end

  def cart_needs_emptying?(shop)
    @cart_shop.present? && @cart_shop != shop && !@cart_empty
  end

  def without_scheme(url)
    url.to_s.sub(%r{\Ahttps?://}, "").presence
  end
end
