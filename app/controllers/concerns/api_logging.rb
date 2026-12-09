# frozen_string_literal: true

# Records every request handled by an API controller in the api_logs table so that API usage can
# be reported on in Metabase.
#
# This is an `around_action` so that it can read the authenticated user straight from the
# controller. It has to be declared before the authentication callbacks: an around callback
# still finishes when a later `before_action` halts the chain (e.g. an invalid API key), so
# those requests are logged too, with no user.
#
# `rescue_from` handlers run outside the callback chain, so an exception raised by an action
# would pass through here before the response status is set. We therefore run the controller's
# own handler from inside the callback to read the real status.
#
# Requests which never reach a controller (unknown routes, throttled requests) are not logged.
#
# Logging is switched on with the "api_logging" feature toggle.
module ApiLogging
  extend ActiveSupport::Concern

  PATH_LIMIT = 255
  USER_AGENT_LIMIT = 512

  included do
    around_action :log_api_request
  end

  private

  def log_api_request(&)
    return yield unless OpenFoodNetwork::FeatureToggle.enabled?(:api_logging)

    # Read the request details up front, before anything gets a chance to change them.
    details = api_request_details

    status = status_of_request(details, &)
    record_api_request(details, status)
  end

  # Returns the status of the response. An exception without a handler is logged and re-raised.
  def status_of_request(details)
    yield
    response.status
  rescue Exception => e # rubocop:disable Lint/RescueException
    # Rack::Timeout::RequestTimeoutException inherits from Exception, not StandardError.
    # We only observe the status here and re-raise whatever we can't handle.
    unless rescue_with_handler(e)
      record_api_request(details, status_for_exception(e))
      raise
    end

    response.status
  end

  def api_request_details
    {
      # request.path excludes the query string on purpose: the v0 and v1 APIs both accept
      # ?token=<api key>, which must not be persisted in plain text.
      path: clean_for_logging(request.path, PATH_LIMIT),
      request_method: clean_for_logging(request.request_method, 10),
      user_agent: clean_for_logging(request.user_agent, USER_AGENT_LIMIT),
      internal: internal_request?,
    }
  end

  # Was the request made by OFN's own front end rather than by an API client?
  # The Darkswarm shopfront and the AngularJS admin call /api/v0 on almost every page, and that
  # traffic would otherwise drown out real API usage.
  def internal_request?
    source = request.get_header("HTTP_ORIGIN").presence || request.referer.presence
    return false if source.blank?

    URI.parse(source).host == request.host
  rescue URI::Error
    false
  end

  # Request strings may contain invalid UTF-8 or null bytes, which PostgreSQL rejects. A failed
  # insert would abort the surrounding transaction, taking the whole request with it, so we
  # scrub before writing rather than rely on the rescue in #record_api_request.
  def clean_for_logging(value, limit)
    value.to_s.dup.force_encoding(Encoding::UTF_8).scrub("").delete("\u0000").truncate(limit)
  rescue StandardError => e
    # Logging must never break an API request. This should not be reachable with the current code
    # but we can't know if call to this method will always be safe.
    Rails.logger.error("ApiLogging failed to clean a value: #{e.class}: #{e.message}")
    ""
  end

  def status_for_exception(exception)
    ActionDispatch::ExceptionWrapper.status_code_for_exception(exception.class.name)
  rescue StandardError
    # Logging must never replace the exception we are about to re-raise.
    500
  end

  def record_api_request(details, status)
    ApiLog.create!(**details, status:, **api_user_attributes)
  rescue StandardError => e
    # Logging must never break an API request. We don't report this to Bugsnag: whatever makes
    # the insert fail is likely to affect every request.
    Rails.logger.error("ApiLogging failed to record a request: #{e.class}: #{e.message}")
  end

  # Anonymous requests get an unsaved Spree::User, and a request with an invalid key never
  # authenticates: both are logged with no user.
  def api_user_attributes
    user = api_user_for_logging

    if user.is_a?(Spree::User) && user.persisted?
      { user_id: user.id }
    elsif user.is_a?(ApiUser)
      { api_client: clean_for_logging(user.id, 255) }
    else
      {}
    end
  end

  # The user to log, for controllers where it isn't `current_api_user`.
  def api_user_for_logging
    current_api_user
  end
end
