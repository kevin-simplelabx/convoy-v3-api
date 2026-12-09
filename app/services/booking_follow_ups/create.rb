# Add Follow-up (V3 F4): ops or finance logged how they chased the client for a booking's money. The latest "follow up again
# on" date becomes bookings.follow_up_on (a follow-up without a date clears it). Written with update_columns: a follow-up must
# not bump the booking's lock_version, or an open Edit Booking form would get a 409.
module BookingFollowUps
  class Create < ApplicationService
    def initialize(booking:, user:, how:, note:, next_on: nil)
      @booking = booking
      @user = user
      @how = how.to_s
      @note = note
      @next_on = parse(next_on)
    end

    def call
      @booking.with_lock do
        follow_up = @booking.follow_ups.build(company_id: @booking.company_id, how: @how, note: @note, next_on: @next_on, by: @user, by_name: @user.shown_name)
        raise Error, follow_up.errors.map(&:message).first || "Invalid follow-up" unless follow_up.save

        @booking.update_columns(follow_up_on: @next_on)
        follow_up
      end
    end

    private

    def parse(value)
      return if value.blank?

      Date.iso8601(value.to_s)
    rescue Date::Error
      raise Error, "Pick today or a later date to follow up again"
    end
  end
end
