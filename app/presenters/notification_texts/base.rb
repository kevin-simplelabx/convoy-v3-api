# Builds one sentence from its params (see NotificationTexts); helpers shared by Driver, App and Child.
module NotificationTexts
  class Base
    MAX_LINES = 5

    def self.keys = public_instance_methods(false).map(&:to_s)

    # company: called only when a sentence needs the company's date format.
    def self.render(key, params, time_format:, company: -> { })
      raise KeyError, "no text #{key} in #{name}" unless keys.include?(key.to_s)

      new(params, time_format, company).public_send(key)
    end

    def initialize(params, time_format, company)
      @p = params.to_h.deep_symbolize_keys
      @time_format = time_format
      @company = company
    end

    private

    attr_reader :p

    def time(value) = TimeText.hm(value, @time_format)
    def short_date(value) = value.to_date.strftime("%a %-d %b")
    def day(value = p[:day]) = %w[today tomorrow].include?(value) ? value : short_date(value)
    def company_date(value) = Company.date_text(value.to_date, @company.call)
    def money(value) = ConvoyApp::Parents::Present.money(value.to_d)

    # One line per change, at most MAX_LINES.
    def lines(texts)
      more = texts.size - MAX_LINES
      (texts.first(MAX_LINES) + [ ("and #{more} more" if more.positive?) ]).compact.join("\n")
    end
  end
end
