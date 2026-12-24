# Preview at /rails/mailers (development), on the seeded SimpleDrive data.
class ReplacementMailerPreview < ActionMailer::Preview
  def change
    SeededPreview.with do
      rep = Replacement.last!
      ReplacementMailer.change(rep, Replacements::Affected.runs(rep).first!, "priya_nair@moe.edu.sg", "Priya Nair", new_vehicle: rep.vehicle&.plate,
                               old_vehicle: rep.original_vehicle.plate, reason: rep.reason)
    end
  end

  # V8-B4: a booking run's bus changed after its Bus Details email.
  def bus_change
    SeededPreview.with do
      run = TripOccurrence.joins(:trip).where.not(trips: { booking_trip_id: nil }).where.not(vehicle_id: nil).first!
      ReplacementMailer.bus_change(run, "lena.tan@example.com", "Lena Tan", new_vehicle: run.vehicle.plate, old_vehicle: "PD997M")
    end
  end
end
