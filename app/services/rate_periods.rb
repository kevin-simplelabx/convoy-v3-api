# What the periods of rate plans (driver pay) and rate cards (client prices) share when they are saved: colours, the
# order in words, and the overlaps someone has checked. Which period is used: PeriodPriority.
module RatePeriods
  module_function

  # The colour number of each period sent: the one sent, else the one it had, else the lowest free (the FE maps them to colours).
  def colours(list, known = {})
    cols = list.map { |p| p[:col].to_s.match?(/\A\d{1,3}\z/) ? p[:col].to_i : known[p[:id].to_i]&.col }
    taken = cols.compact
    cols.map { |c| c || (0..).find { taken.exclude?(it) }.tap { |free| taken << free } }
  end

  # "Priority: Weekend and PH, Off Peak, Peak" for the audit log when periods that stay changed places, else nil.
  def order_text(before_ids, periods)
    after = periods.map(&:id)
    return if (before_ids & after) == (after & before_ids)

    "Priority: #{periods.map(&:name).join(', ')}"
  end

  # "Saved Standard. Check the overlaps shown": a save is never stopped by an overlap. priority: a Summary.
  def saved_text(text, priority) = priority[:unchecked_overlaps].positive? ? "#{text}. Check the overlaps shown" : text

  # Marks a pair as looked at, with its days and times as they are now.
  def check!(owner, used, other, user)
    owner.period_checks.where(used_period_id: other.id, other_period_id: used.id).delete_all
    owner.period_checks.find_or_initialize_by(used_period_id: used.id, other_period_id: other.id)
         .update!(signature: PeriodPriority.signature(used, other), checked_by: user, checked_at: Time.current)
  end

  # After a save. pairs: [{ used_position, other_position }] checked while editing (places in the list sent). Checks of
  # periods that are gone go too.
  def save_checks!(owner, periods, pairs, user)
    ids = periods.map(&:id)
    owner.period_checks.where.not(used_period_id: ids).or(owner.period_checks.where.not(other_period_id: ids)).delete_all
    pairs_of(periods, pairs).each { |used, other| check!(owner, used, other, user) }
  end

  # [[used, other]] of the pairs sent, the higher one first; anything else is ignored.
  def pairs_of(periods, pairs)
    Array(pairs).filter_map do |pair|
      used, other = pair.to_h.symbolize_keys.values_at(:used_position, :other_position).map { Integer(it, exception: false) }
      [ periods[used], periods[other] ] if used && other && used >= 0 && used < other && other < periods.size
    end
  end
end
