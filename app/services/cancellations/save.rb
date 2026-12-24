# Save a cancellation policy (Convoy OS: Bookings > Cancellation Policy for the company; Managed Clients > Cancellation
# Policy for a client: own false = follow the company's, its own tiers removed). Tiers as the dialog sends them:
# [{ when: hours | day, hours, fee: pct | amount, value }]. Checks (prototype cxPolVals): hours set for each "under X hours"
# tier, % from 0 to 100, a fixed fee 0 or more, one On the Day tier, no two tiers with the same hours, 1 to 6 tiers.
module Cancellations
  class Save < ApplicationService
    def self.attributes(tier, position)
      { position:, on_the_day: tier.day?, hours: tier.hours, fee_kind: tier.amount? ? "amount" : "pct", pct: tier.pct, amount: tier.amount }
    end

    # client: nil = the company's policy.
    def initialize(tiers:, client: nil, own: true)
      @client = client
      @own = client.nil? || ActiveModel::Type::Boolean.new.cast(own)
      @rows = Array(tiers).map { it.respond_to?(:to_unsafe_h) ? it.to_unsafe_h : it.to_h }.map(&:symbolize_keys)
    end

    def call
      CancellationPolicy.transaction do
        record = @client ? @client.cancellation_policy : Policy.company_record
        if !@own
          record&.destroy!
          @client.association(:cancellation_policy).reset
          return nil
        end

        tiers = parse
        record ||= CancellationPolicy.create!(client: @client)
        record.tiers.delete_all
        tiers.each_with_index { |t, i| record.tiers.create!(company_id: record.company_id, **self.class.attributes(t, i)) }
        record.touch
        record.tiers.reset
        record
      end
    end

    private

    def parse
      raise Error.new("Add at least one tier to the policy", field_code: "required", field: :tiers) if @rows.empty?
      raise Error.new("A policy takes up to #{CancellationPolicy::MAX_TIERS} tiers. Remove one and save again", field: :tiers) if @rows.size > CancellationPolicy::MAX_TIERS

      tiers = @rows.each_with_index.map { |row, index| tier(row, index) }
      raise Error.new("There is more than one On the Day tier. Keep one", field: :tiers) if tiers.count(&:day?) > 1

      hours = tiers.reject(&:day?).map(&:hours)
      dup = hours.tally.find { |_, n| n > 1 }&.first
      raise Error.new("Two tiers say Under #{dup} hours. Change one of them", field: :tiers) if dup

      tiers
    end

    def tier(row, index)
      at = "tiers[#{index}]"
      name = "Tier #{index + 1}"
      day = row[:when].to_s == "day"
      raise Error.new("#{name}: pick Under X hours or On the day", field: "#{at}.when") unless day || row[:when].to_s == "hours"

      hours = nil
      unless day
        hours = Integer(row[:hours].to_s, exception: false)
        raise Error.new("#{name}: enter the hours, a whole number above 0", field_code: "required", field: "#{at}.hours") unless hours&.positive?
      end
      value = BigDecimal(row[:value].to_s, exception: false)
      case row[:fee].to_s
      when "pct"
        raise Error.new("#{name}: enter a whole percentage from 0 to 100", field: "#{at}.value") unless value && value.frac.zero? && value.between?(0, 100)

        Tier.new(hours:, day:, pct: value.to_i, amount: nil)
      when "amount"
        raise Error.new("#{name}: enter a fixed fee of S$0 or more", field: "#{at}.value") unless value && value >= 0

        Tier.new(hours:, day:, pct: nil, amount: value.round(2))
      else raise Error.new("#{name}: pick a % of the price or a fixed S$ fee", field: "#{at}.fee")
      end
    end
  end
end
