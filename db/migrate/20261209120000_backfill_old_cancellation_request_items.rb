# Requests from before 17/11 recorded no trips: the old BookingCancelRequest#trips fell back to the request's trip, the
# day's trips or every trip of the booking. The rework of 08/12 (ReworkBookingCancellations) read only the recorded trips,
# so those requests showed "0 trips" and S$0 (OS API-ISSUES #44). This gives them their items as the old fallback did; the
# fee quoted then (policy_fee on the request) is shared by price, the last trip taking the rounding.
class BackfillOldCancellationRequestItems < ActiveRecord::Migration[8.1]
  def up
    ActsAsTenant.without_tenant do
      BookingCancellation.where(kind: "request").where.missing(:items).includes(booking: { days: { trips: :points } }).find_each do |row|
        trips = row.booking.days.sort_by(&:date).flat_map { |d| d.trips.sort_by(&:start_time) }
        trips = case row.scope
        when "trip" then trips.select { it.id == row.booking_trip_id }
        when "day" then trips.select { it.booking_day_id == row.booking_day_id }
        else trips
        end
        next if trips.empty?

        fees = share(row.policy_fee.to_d, trips.map { it.estimate_amount.to_d })
        trips.each_with_index do |t, i|
          row.items.create!(company_id: row.company_id, booking_trip: t, trip_date: t.date, start_time: t.start_time, label: t.kind_name,
                            pickup: t.out_points.first&.name, dropoff: (t.out_points.last&.name unless t.disposal?),
                            price: t.estimate_amount.to_d, policy_fee: fees[i], confirmed: true)
        end
        row.update_columns(value: trips.sum(0.to_d) { it.estimate_amount.to_d }) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end

  def down; end

  private

  def share(total, prices)
    sum = prices.sum
    out = prices.map { sum.positive? ? (total * it / sum).round(2) : (total / prices.size).round(2) }
    out[-1] += total - out.sum
    out
  end
end
