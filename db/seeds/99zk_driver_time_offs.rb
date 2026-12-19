# V5-B1 Driver Time Off on the Scheduler (SimpleDrive): Eric Pang's Medical Appointment over his first run from tomorrow on
# PD997M (to decide, the clinic's letter attached), and Daniel Wong's Leave (Whole Day) on the two days he covers the Driver
# Away on PD3318K (43_replacements; a cover still ahead when there is one): the block shows on PD3318K, its first run there kept. Safe to run twice.
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  eric = Driver.kept.find_by(name: "Eric Pang")
  daniel = Driver.kept.find_by(name: "Daniel Wong")
  next if eric.nil? || daniel.nil? || DriverTimeOff.exists?(note: "Dental appointment at Bedok Polyclinic")

  bus = Vehicle.kept.find_by(plate: "PD997M")
  run = bus && TripOccurrence.visible.scheduled.where(vehicle: bus, date: (Date.current + 1)..(Date.current + 8)).where(end_time: ...1440).order(:starts_at).first
  if run
    DriverTimeOffs::Save.call(time_off: DriverTimeOff.new, user: admin, files: [ SeedFiles.open("scheduler", "clinic-appointment-letter.pdf") ],
                              attributes: { driver_id: eric.id, kind: "medical", starts_on: run.date, start_time: [ run.start_time - 30, 0 ].max,
                                            end_time: [ run.start_time + 90, 1439 ].min, note: "Dental appointment at Bedok Polyclinic" })
  end

  covers = Replacement.where(kind: "drv", scope: "range", driver: daniel)
  away = covers.where(ends_on: Date.current..).order(:starts_on).first || covers.find_by(reason: "Seed sample")
  next unless away

  leave = DriverTimeOffs::Save.call(time_off: DriverTimeOff.new, user: admin,
                                    attributes: { driver_id: daniel.id, kind: "leave_day", starts_on: away.starts_on, ends_on: away.ends_on,
                                                  note: "Annual leave (approved after the cover was set)" })
  first = DriverTimeOffBlocks.new([ leave ], from: leave.starts_on, to: leave.ends_on).by_time_off.dig(leave.id, :overlaps).first
  leave.keeps.create!(occurrence_id: first[:occurrence_id], occurrence_date: first[:date], kept_by: admin) if first
end
