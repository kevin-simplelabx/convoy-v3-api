# Staff Access confirmation page (public, no sign-in, HTML rendered by the API — no FE screen): the client's contact opens
# the emailed link, sees "<company> wants to show its shuttles to everyone with an email at <domain> in the Convoy App.
# Confirm?" and answers Confirm / This Is Not Right. Opening the page changes nothing (mail scanners open links); only the
# POST answers. Throttled per IP in config/initializers/rack_attack.rb.
# ActionController::Base (not API) so the ERB page renders; no session or cookie: the token in the URL is the only key,
# so there is no forgery token to check.
class DomainConfirmationsController < ActionController::Base
  ANSWERS = %w[confirm not_right].freeze

  skip_forgery_protection
  before_action :page_headers

  # GET /domain_confirmations/:token
  def show
    row = ClientEmailDomain.for_token(params[:token])
    state = if !row then :invalid
    elsif !row.sent? then :answered
    elsif row.link_expired? then :expired
    else :ask
    end
    page(state, row)
  end

  # POST /domain_confirmations/:token (answer=confirm | not_right)
  # Any other answer (or none) changes nothing and shows the page again.
  def answer
    return show unless ANSWERS.include?(params[:answer])

    state, row = StaffAccess::Answer.call(token: params[:token], confirm: params[:answer] == "confirm")
    page(state, row)
  end

  private

  def page(state, row)
    @state = state
    @row = row
    @company = row&.company&.name
    render "domain_confirmations/page", formats: :html, layout: false, status: state == :invalid ? :not_found : :ok
  end

  # The token is in the URL: never cached, never sent on as a referrer, never framed.
  def page_headers
    response.headers["Cache-Control"] = "no-store"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Content-Security-Policy"] = "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'"
  end
end
