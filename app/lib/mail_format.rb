# Values in emails are sent already formatted (mail_designs/README.md): "S$1,234.50", "15 Jan 2027", "8:30 AM".
module MailFormat
  module_function

  def money(x) = x && "#{'-' if x.to_d.negative?}S$#{ActiveSupport::NumberHelper.number_to_delimited(format('%.2f', x.to_d.abs.round(2)))}"
  # Without thousands separators, for short server-made lines. A negative amount is -S$5.00.
  def sgd(x) = "#{'-' if x.to_d.round(2).negative?}S$#{format('%.2f', x.to_d.abs)}"
  def date(d) = d&.strftime("%-d %b %Y")
  # A time of day (minutes) or a moment, in the company's Time Format (V9-A1).
  def time(t, company) = t.is_a?(Integer) ? Company.time_text(t, company) : Company.time_text_at(t, company)
end
