# The booking link's check before Cancel or Accept Changes (V8-B2, Q7): the last 4 digits of the mobile used to book —
# coordinator_phone, else the booking user's mobile (Convoy App account; a Client Portal user's linked app account).
# No mobile at all: contact_company (the page shows the company phone). 5 wrong answers in a row lock both actions for
# 1 hour (link_locked); a right answer resets the count. The count is written in its own transaction (under the booking's
# row lock) so a wrong answer is kept even though the request fails; update_columns: no audit, no lock_version bump.
module BookingLinks
  module Guard
    MAX_TRIES = 5
    LOCK_FOR = 1.hour

    module_function

    # The mobile used to book (nil when there is none).
    def phone(booking)
      booking.coordinator_phone.presence || booking.created_by_app_account&.mobile&.value ||
        booking.created_by_client_user&.app_account&.mobile&.value
    end

    # The digits the booker must key in, or nil when the booking has no mobile.
    def last4(booking)
      digits = phone(booking).to_s.gsub(/\D/, "")
      digits.length >= 4 ? digits[-4..] : nil
    end

    # Convoy App Add a Booking (V8-B3, bk-link.js samePhone): the account's mobile is the one used to book when their last
    # 8 digits are equal; then the Booking ID alone is enough.
    def same_phone?(booking, mobiles)
      digits = ->(x) { x.to_s.gsub(/\D/, "")[-8..] }
      own = digits.(phone(booking))
      own.present? && mobiles.any? { digits.(it) == own }
    end

    def locked?(booking, now = Time.current) = booking.link_locked_until.present? && booking.link_locked_until > now
    def tries_left(booking) = MAX_TRIES - booking.link_failed_attempts.to_i

    # Raises ApplicationService::Error unless the answer is right. locked_what: what the lock stops, for its message.
    def check!(booking, answer, now: Time.current, locked_what: "Cancelling and accepting are")
      expected = last4(booking)
      row = nil
      result = Booking.transaction do
        row = Booking.lock.find(booking.id)
        next :locked if locked?(row, now)
        next :no_mobile if expected.nil?
        next :blank unless answer.to_s.match?(/\A\d{4}\z/)

        if ActiveSupport::SecurityUtils.secure_compare(answer.to_s, expected)
          row.update_columns(link_failed_attempts: 0, link_locked_until: nil) if row.link_failed_attempts.positive? || row.link_locked_until
          next :ok
        end

        tries = row.link_failed_attempts + 1
        if tries >= MAX_TRIES
          row.update_columns(link_failed_attempts: 0, link_locked_until: now + LOCK_FOR)
          next :locked
        end
        row.update_columns(link_failed_attempts: tries)
        :wrong
      end
      # The count as now saved, without reloading the booking's loaded trips.
      %w[link_failed_attempts link_locked_until].each { booking[it] = row[it] }
      booking.clear_attribute_changes(%w[link_failed_attempts link_locked_until])
      raise_for(result, booking, locked_what) unless result == :ok
    end

    def raise_for(result, booking, locked_what = "Cancelling and accepting are")
      company = booking.company.decorate.display_name
      phone = PhoneNormalizer.display(booking.company.ops_phone).presence
      call = "call #{company}#{" on #{phone}" if phone}"
      case result
      when :locked
        raise ApplicationService::Error.new("Too many wrong tries. #{locked_what} locked until #{booking.company.format_time_at(booking.link_locked_until)}. To change the booking now, #{call}",
                                            code: "link_locked", details: { locked_until: booking.link_locked_until })
      when :no_mobile
        raise ApplicationService::Error.new("This booking has no mobile number to check. To change it, #{call}", code: "contact_company")
      when :blank
        raise ApplicationService::Error.new("Enter the last 4 digits of the mobile number used to book", code: "last4_needed", field: :last4, field_code: "required")
      else
        left = tries_left(booking)
        raise ApplicationService::Error.new("These digits do not match the booking. Check the mobile number used to book: #{left} #{left == 1 ? 'try' : 'tries'} left",
                                            code: "last4_wrong", field: :last4, details: { tries_left: left })
      end
    end
  end
end
