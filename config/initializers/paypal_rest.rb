# frozen_string_literal: true

# Use system CA certificates instead of the SDK's outdated bundle, as in paypal.rb.
# https://github.com/openfoodfoundation/openfoodnetwork/issues/5855
module PaypalRestSystemCertificates
  def create_connection(client_configuration)
    super.tap { |connection| connection.ssl[:ca_file] = nil }
  end
end

require 'apimatic_faraday_client_adapter'
CoreLibrary::FaradayClient.prepend(PaypalRestSystemCertificates)
