# V9-B1, once: the order of the periods becomes their priority. The Takes Priority period of a rate plan and the override
# periods of a rate card go first, the rest keep their order, and their overlaps count as checked, so pay and prices stay
# the same. Each period gets the colour of its old place. Safe to run twice: only owners with periods and no colours yet
# are coloured, and moving first what is first changes nothing.
class OrderRatePeriodsByPriority < ActiveRecord::Migration[8.1]
  DAYS = %w[mon tue wed thu fri sat sun ph].freeze
  # owner type, owner table, period table, its owner column, range table, its period column, start, end, "is it on top"
  SOURCES = [
    [ "PayRatePlan", "pay_rate_plans", "pay_rate_periods", "pay_rate_plan_id", "pay_rate_period_ranges", "pay_rate_period_id", "start_time", "end_time",
      "COALESCE(o.priority_period_id = p.id, FALSE)" ],
    [ "RateCard", "rate_cards", "rate_card_periods", "rate_card_id", "rate_card_ranges", "rate_card_period_id", "starts_at", "ends_at", "p.override" ]
  ].freeze

  def up
    SOURCES.each do |type, owners, periods, owner_id, ranges, period_id, from, to, top|
      safety_assured do
        rows = select_all(<<~SQL.squish).to_a
          SELECT p.id, p.#{owner_id} AS owner_id, o.company_id, to_json(p.days)::text AS days, #{top} AS top, p.col,
                 COALESCE((SELECT string_agg(r.#{from} || '-' || r.#{to}, '+' ORDER BY r.#{from}, r.#{to}) FROM #{ranges} r WHERE r.#{period_id} = p.id), '') AS times
          FROM #{periods} p JOIN #{owners} o ON o.id = p.#{owner_id} ORDER BY p.#{owner_id}, p.position, p.id
        SQL
        rows.group_by { it["owner_id"] }.each_value { |list| move(type, periods, list) }
      end
    end
  end

  def down; end # the order alone gives the same rates

  private

  def move(type, table, list)
    list.each_with_index { |p, i| execute("UPDATE #{table} SET col = #{i} WHERE id = #{p['id']}") } if list.all? { it["col"].zero? }

    top, rest = list.partition { it["top"] }
    return if top.empty?

    (top + rest).each_with_index { |p, i| execute("UPDATE #{table} SET position = #{i} WHERE id = #{p['id']}") }
    top.product(rest).each do |used, other|
      execute(<<~SQL.squish)
        INSERT INTO rate_period_checks (company_id, owner_type, owner_id, used_period_id, other_period_id, signature, checked_at, created_at, updated_at)
        VALUES (#{used['company_id']}, #{quote(type)}, #{used['owner_id']}, #{used['id']}, #{other['id']}, #{quote("#{sign(used)} > #{sign(other)}")}, NOW(), NOW(), NOW())
        ON CONFLICT (owner_type, owner_id, used_period_id, other_period_id) DO NOTHING
      SQL
    end
  end

  # As PeriodPriority.signature.
  def sign(period) = "#{(DAYS & JSON.parse(period['days'])).join(',')} #{period['times']}"
end
