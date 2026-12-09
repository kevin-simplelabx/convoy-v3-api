# Preview at /rails/mailers (development), on the seeded SimpleDrive data.
class ReplacementMailerPreview < ActionMailer::Preview
  def change
    SeededPreview.with do
      rep = Replacement.last!
      ReplacementMailer.change(rep, Replacements::Affected.runs(rep).first!, "priya_nair@moe.edu.sg", "Priya Nair", new_vehicle: rep.vehicle&.plate,
                               old_vehicle: rep.original_vehicle.plate, reason: rep.reason)
    end
  end
end
