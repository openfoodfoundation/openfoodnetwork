# frozen_string_literal: true

module ApplicationHelper
  include RawParams

  def error_message_on(object, method, options = {})
    object = convert_to_model(object)
    obj = object.respond_to?(:errors) ? object : instance_variable_get("@#{object}")

    return "" unless obj && obj.errors[method].present?

    errors = obj.errors[method].map { |err| h(err) }.join('<br />').html_safe # rubocop:disable Rails/OutputSafety

    if options[:standalone]
      content_tag(
        :div,
        content_tag(:span, errors, class: 'formError standalone'),
        class: 'checkout-input'
      )
    else
      content_tag(:span, errors, class: 'formError')
    end
  end

  # Checks whether a feature is enabled for any of the given actors.
  def feature?(feature, *actors)
    OpenFoodNetwork::FeatureToggle.enabled?(feature, *actors)
  end

  # The product grid view comes with the server-rendered Turbo cart,
  # which replaces the AngularJS cart in the shopfront.
  # It is enabled per shop, in the shop preferences, and always on product pages
  # because their variants are added to the cart with the same components.
  def use_turbo_cart?
    product_page? || current_distributor&.shopfront_grid_view? || false
  end

  def product_page?
    controller_path == "products" && action_name == "show"
  end

  # Products of the shop link to their own page instead of opening a modal.
  def product_pages?(enterprise)
    feature?("product-pages", spree_current_user, enterprise)
  end

  # BCP 47 tag for `<html lang>`, e.g. "en-AU" for the :en_AU locale.
  # JavaScript bundles also read it to localise libraries like moment.
  def html_lang
    I18n.locale.to_s.tr("_", "-")
  end

  # Captured content is already escaped HTML, and HAML escapes attribute values
  # again. Decode it for use in an attribute. Never output the result as raw HTML.
  def plain_content_for(name)
    CGI.unescapeHTML(content_for(name).to_s).strip
  end

  def language_meta_tags
    return if I18n.available_locales.one?

    I18n.available_locales.map do |locale|
      tag.link(
        hreflang: locale.to_s.gsub("_", "-").downcase,
        href: "#{request.protocol}#{request.host_with_port}/locales/#{locale}"
      )
    end.join("\n").html_safe # rubocop:disable Rails/OutputSafety
  end

  def ng_form_for(name, *args, &)
    options = args.extract_options!

    form_for(name, *(args << options.merge(builder: AngularFormBuilder)), &)
  end

  def body_classes(hide_menu, shopfront_layout)
    classes = []
    classes << "off-canvas" unless hide_menu
    classes << shopfront_layout
  end

  def cache_with_locale(key = nil, options = {}, &block)
    cache(cache_key_with_locale(key, I18n.locale), options) do
      yield(block)
    end
  end

  # Update "v1" to invalidate existing cache key
  def cache_key_with_locale(key, locale)
    Array.wrap(key) + [
      :v3,
      locale.to_s,
      I18nDigests.for_locale(locale),
      I18nDigests.for_locale(:en)
    ]
  end

  def pdf_stylesheet_pack_tag(source)
    # FerrumPdf uses the current page URL to resolve relative asset paths.
    stylesheet_pack_tag(source, media: "all")
  end
end
