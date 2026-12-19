# V5-F3: two unfinished New Trip forms for ops@simpledrive.sg, so the "You have a trip you did not finish" strip has rows (one
# older than 7 days, shown orange). Fixed ids, so a second run changes nothing.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  [
    [ "6f1c9a52-3d0e-4b7a-9c61-0a4e5d2b7f10", 9.days.ago,
      { "kind" => "Ad Hoc / Charter", "title" => "Changi corporate transfer", "customer" => "Google", "date" => (Date.current + 21).iso8601,
        "pts" => [ "Changi Airport T3", "Marina Bay Sands", "Google Asia Pacific" ], "price" => 0 } ],
    [ "b2d84e17-5a93-4c0f-8e26-71c3f9a0d845", 2.hours.ago,
      { "kind" => "Ad Hoc / Charter", "title" => "", "customer" => "", "date" => (Date.current + 3).iso8601, "pts" => [ "Sentosa Gateway" ], "price" => 0 } ]
  ].each do |id, saved, form|
    draft = TripDraft.find_or_initialize_by(id:)
    next if draft.persisted?

    draft.assign_attributes(user: ops, form:, first_saved_at: saved, created_at: saved, updated_at: saved)
    draft.summarize!
    draft.save!
  end
end
