# Every error leaves the API as { error: { code, message, details } } with the matching HTTP status.
module ErrorHandling
  extend ActiveSupport::Concern

  class Unauthenticated < StandardError; end

  included do
    rescue_from StandardError, with: :render_internal_error unless Rails.env.local?
    rescue_from Unauthenticated, with: -> { render_error(:unauthorized, "Sign in to continue") }
    rescue_from ActiveRecord::RecordNotFound, with: -> { render_error(:not_found, "Not found") }
    rescue_from ActiveRecord::RecordInvalid, with: ->(e) { render_invalid(e.record) }
    rescue_from ActiveRecord::RecordNotDestroyed, with: ->(e) { render_invalid(e.record) }
    rescue_from ActiveRecord::NotNullViolation, with: :render_not_null
    rescue_from ActiveRecord::StaleObjectError, with: :render_stale
    rescue_from Workspace::Held, with: ->(e) { render_error(:conflict, "#{e.by} is moving this trip right now", code: "held", details: { by: e.by }) }
    rescue_from ActionController::ParameterMissing, with: ->(e) { render_error(:bad_request, e.message) }
    rescue_from Pundit::NotAuthorizedError, with: :render_forbidden
    rescue_from ApplicationService::Error, with: ->(e) { render_error(:unprocessable_content, e.message, code: e.code || "invalid", details: e.details) }
    rescue_from ApplicationService::Forbidden, with: ->(e) { render_error(:forbidden, e.message, code: e.code, details: e.details) }
    rescue_from ActsAsTenant::Errors::NoTenantSet, with: -> { render_error(:unprocessable_content, "Pick a company first") }
    rescue_from Routing::Client::Unavailable, with: :render_routing_unavailable
    rescue_from Geo::OneMap::Unavailable, with: :render_geo_unavailable
  end

  private

  def render_error(status, message, details: nil, code: nil)
    body = { code: code || Rack::Utils::SYMBOL_TO_STATUS_CODE.key(Rack::Utils.status_code(status)).to_s, message: }
    body[:details] = details if details
    render json: { error: body }, status:
  end

  # An old lock_version: when the last change was made by a person, details { by, at } name them ("Name just moved this trip").
  def render_stale(exception)
    change = Workspace.last_change(exception.record)
    message = change ? "#{change[:by]} just changed this. Reload and try again" : "Someone else changed this just now. Reload and try again"
    render_error(:conflict, message, details: change)
  end

  def render_invalid(record)
    render_error(:unprocessable_content, record.errors.full_messages.to_sentence.presence || "Invalid",
                 details: record.errors.to_hash(true), code: "invalid")
  end

  # Safety net: a required column left empty that no validation caught (a multipart "" is nil) is a 422, not a 500.
  def render_not_null(exception)
    Rails.error.report(exception, handled: true)
    column = exception.cause.try(:result)&.error_field(PG::Result::PG_DIAG_COLUMN_NAME)
    return render_error(:unprocessable_content, "Fill in the required fields", code: "invalid") unless column

    render_error(:unprocessable_content, "#{column.humanize} can't be empty", code: "invalid", details: { column => [ "can't be empty" ] })
  end

  def render_forbidden(exception)
    message = current_user.try(:convoy_admin?) && exception.query.to_s != "show?" ?
      "View only. Convoy Admin cannot change company data" : "You do not have access to this"
    render_error(:forbidden, message)
  end

  # The routing service is down, or answered something that is not its API (an old image: "Cannot POST /optimise").
  # The upstream text goes to the error log only, never to the screen.
  def render_routing_unavailable(exception)
    Rails.error.report(exception, handled: true)
    render_error(:service_unavailable, "Routing service is not available", code: "routing_unavailable")
  end

  # OneMap cannot be reached (or the token cannot be had). The upstream text goes to the error log only.
  def render_geo_unavailable(exception)
    Rails.error.report(exception, handled: true)
    render_error(:service_unavailable, "The map search is not available", code: "geo_unavailable")
  end

  def render_internal_error(exception)
    Rails.error.report(exception, handled: true)
    render_error(:internal_server_error, "Something went wrong")
  end
end
