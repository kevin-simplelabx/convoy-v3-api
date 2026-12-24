# Publish a Payment & Refund Policy version from a date (today or later), checked as Convoy OS does. A version that has
# not started yet is replaced (it keeps its number); otherwise the next number.
module Policies
  class Publish < ApplicationService
    def initialize(school, params, user:)
      @school = school
      @p = params
      @user = user
    end

    def call
      eff = date(@p[:effective_on]) or raise Error.new("Pick the date this version applies from", field: :effective_on)
      raise Error.new("#{Company.date_text(eff)} is in the past. Pick today or a later date", field: :effective_on) if eff < Date.current

      check!
      SchoolPolicyVersion.transaction do
        scheduled = @school.policy_versions.where("effective_on > ?", Date.current).order(:effective_on).to_a
        number = scheduled.first&.version || (@school.policy_versions.maximum(:version).to_i + 1)
        scheduled.each(&:destroy!)
        v = @school.policy_versions.create!(@p.slice(*FIELDS).merge(version: number, effective_on: eff, published_by: @user))
        Array(@p[:reminders]).each.with_index(1) { |r, i| v.reminders.create!(r.slice(*REMINDER_FIELDS).merge(position: i)) }
        v
      end
    end

    private

    def n?(x) = x.present? && x.to_s.match?(/\A\d+(\.\d+)?\z/)

    def check!
      p = @p
      raise Error.new("Enter how many days before the period fares are due", field: :due_days_before) if p[:due_rule] == "before" && !n?(p[:due_days_before])
      raise Error.new("Pick a due day from 1 to 28", field: :due_day) if p[:due_rule] == "day" && !p[:due_day].to_i.between?(1, 28)
      raise Error.new("Enter the grace period and the overdue flag days", field: n?(p[:late_grace_days]) ? :late_flag_days : :late_grace_days) unless n?(p[:late_grace_days]) && n?(p[:late_flag_days])
      raise Error.new("Enter the late fee amount", field: :late_flat) if p[:late_type] == "flat" && !n?(p[:late_flat])
      raise Error.new("Enter the monthly interest percentage", field: :late_pct) if p[:late_type] == "pct" && !n?(p[:late_pct])

      list = Array(p[:reminders])
      raise Error.new("Keep at least one reminder", field: :reminders) if list.empty?

      list.each do |r|
        channels = %i[email whatsapp app].select { r[it] }
        bad = channels.empty? || (r[:email] && (r[:email_subject].blank? || r[:email_body].blank?)) || (r[:whatsapp] && r[:whatsapp_body].blank?) ||
              (r[:app] && (r[:app_title].blank? || r[:app_body].blank?)) || (r[:timing] != "on" && !n?(r[:days]))
        raise Error.new("#{when_text(r)}: pick a channel and fill in each of its messages", field: "reminders[#{list.index(r)}]") if bad
      end
      raise Error.new("Enter the notice period and the refund timeline", field: n?(p[:withdrawal_notice]) ? :refund_within_days : :withdrawal_notice) unless n?(p[:withdrawal_notice]) && n?(p[:refund_within_days])
      raise Error.new("Enter the deposit and the registration fee (0 when there is none)", field: n?(p[:deposit_amount]) ? :registration_fee : :deposit_amount) unless n?(p[:deposit_amount]) && n?(p[:registration_fee])
      unless n?(p[:address_notice_days]) && n?(p[:address_max_days]) && p[:address_max_days].to_i >= p[:address_notice_days].to_i
        raise Error.new("Enter the change of address notice, and how far ahead it can be booked (at least the notice)", field: n?(p[:address_notice_days]) ? :address_max_days : :address_notice_days)
      end
      raise Error.new("Enter the acknowledgement text parents tick", field: :ack_text) if p[:ack_required] && p[:ack_text].blank?
    end

    def when_text(r)
      return "On the due date" if r[:timing] == "on"

      "#{r[:days].to_i} day#{'s' unless r[:days].to_i == 1} #{r[:timing] == 'before' ? 'before' : 'after'} due"
    end

    def date(v)
      v.present? ? Date.iso8601(v.to_s) : nil
    rescue Date::Error
      raise Error.new("The effective date cannot be read. Enter it like 2026-11-02", field: :effective_on)
    end
  end
end
