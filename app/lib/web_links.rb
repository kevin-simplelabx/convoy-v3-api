# Links in emails to the front ends: Convoy OS (OS_WEB_URL), Client Portal (PORTAL_WEB_URL) and the Convoy App
# (APP_WEB_URL, a universal link the app opens). Each front end must serve the paths used here
# (.api-documents/emails.md).
module WebLinks
  BASES = { os: "OS_WEB_URL", portal: "PORTAL_WEB_URL", app: "APP_WEB_URL" }.freeze
  DEFAULTS = { os: "https://os.convoy.sg", portal: "https://portal.convoy.sg", app: "https://app.convoy.sg" }.freeze

  module_function

  # WebLinks.url(:os, "/reset-password", token: "abc") → "https://os.convoy.sg/reset-password?token=abc"
  def url(front_end, path, **query)
    base = ENV.fetch(BASES.fetch(front_end), DEFAULTS.fetch(front_end)).chomp("/")
    query.compact_blank.any? ? "#{base}#{path}?#{query.compact_blank.to_query}" : "#{base}#{path}"
  end
end
