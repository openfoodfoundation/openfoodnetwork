# frozen_string_literal: true

class DfcBuilder
  # Unlimited stock is expressed as a negative number.
  #
  # An empty value doesn't mean anything in the semantic web: the absence of
  # data contains no information. So we can't leave the limitation out to say
  # that stock is unlimited. The negative number is what the DFC came up with
  # and it's used by the Shopify integration (FDC).
  #
  # https://github.com/openfoodfoundation/openfoodnetwork/issues/14798#issuecomment-5986714439
  #
  # Stock items preloaded with the variant are summed without a query.
  def self.stock_limitation(variant)
    return -1 if variant.on_demand

    if variant.association(:stock_items).loaded?
      variant.loaded_on_hand
    else
      variant.total_on_hand
    end
  end

  def self.urls
    DfcProvider::Engine.routes.url_helpers
  end

  def self.extract_semantic_id(item)
    item.respond_to?(:semanticId) ? item.semanticId : item.to_s
  end
end
