class BusChangeNoticeDecorator < ApplicationDecorator
  def audience_text = BusChangeNotices.audience_text(audience)

  # Minutes to the first changed run (nil once it has started).
  def minutes_left(now = Time.current)
    left = ((first_run_at - now) / 60).floor
    left.negative? ? nil : left
  end

  # When Convoy sends a Keep Pending notice by itself.
  def auto_send_at = pending? && send_at.nil? ? first_run_at - BusChangeNotices::ASK_FROM : nil

  def can_send(now = Time.current) = sendable?(now)

  # The hour Delay To / Send Later starts at; nil when only Send Now is left.
  def send_later_default(now = Time.current) = sendable?(now) ? BusChangeNotices.send_later(now, first_run_at) : nil

  # Orange edge on the page: a pending notice for a trip under 6 hours away.
  def urgent(now = Time.current) = pending? && first_run_at > now && first_run_at - now < BusChangeNotices::URGENT

  # Who sent or decided: a user's name, "Convoy (automatic)" for auto / closed by Convoy, nil while pending.
  def decided_by_name
    return nil if pending?
    return "Convoy (automatic)" if status == "auto" || (status == "not_sent" && closed_reason)

    decided_by&.name
  end
end
