require "rails_helper"

# V9-R6: a bell / inbox line keeps its data; the words are built when read, so a change of Time Format shows on old lines.
RSpec.describe NotificationTexts do
  def text(klass, key, format = "12", **params)
    klass.render(key, params.as_json, time_format: format, company: -> { build(:company, date_format: "dmy") }).map { it.tr(" ", " ") }
  end

  # One line per sentence: text_key => [params, title, body].
  driver = {
    run_assigned: [ { trip: "MBC", day: "today", at: 450 }, "New trip assigned", "MBC on today, 7:30 AM. Open it to see the stops." ],
    series_assigned: [ { trip: "MBC", date: "2026-12-29", at: 450, days: [ 1, 2, 3, 4, 5 ], until: nil }, "New recurring trip",
                       "MBC. First trip Tue 29/12/2026, 7:30 AM. Every weekday | no end date." ],
    run_unassigned: [ { trip: "MBC", day: "tomorrow", at: 450 }, "Trip given to another driver", "MBC on tomorrow, 7:30 AM is now driven by another driver." ],
    run_removed: [ { trip: "MBC", day: "today", at: 1050 }, "Trip removed", "MBC on today, 5:30 PM is no longer planned." ],
    run_new_bus: [ { trip: "MBC", day: "today", at: 450, plate: "PC1A" }, "Trip changed", "MBC on today, 7:30 AM is now on PC1A." ],
    run_new_time: [ { trip: "MBC", day: "today", at: 450 }, "Trip changed", "MBC on today, 7:30 AM now starts at 7:30 AM." ],
    trip_cancelled: [ { trip: "MBC", day: "today", at: 450 }, "Trip cancelled", "MBC today, 7:30 AM was cancelled." ],
    trip_restored: [ { trip: "MBC", day: "2026-12-31", at: 450 }, "Trip back on", "MBC Thu 31 Dec, 7:30 AM is back on." ],
    time_changed: [ { trip: "MBC", date: "2026-12-31", at: 450, was: 435, why: "Road works" }, "Time changed: Thu 31 Dec",
                    "MBC now starts at 7:30 AM instead of 7:15 AM. Why: Road works" ],
    vehicle_assigned: [ { plate: "PC1A", day: "today", at: 720 }, "Vehicle assigned: PC1A",
                        "From 12:00 PM today. Take it over before your first trip: walk around it, check it and take the photos the app asks for." ],
    bus_changes: [ { changes: [ { trip: "MBC", scope: "later", day: "tomorrow", at: 450, plate: "PC1A", was: "PC2B" } ] }, "Bus change",
                   "MBC from tomorrow, 7:30 AM: now on PC1A (was PC2B)." ],
    route_changed: [ { changes: [ { trip: "MBC", from: "2027-01-04", one_day: false,
                                    items: [ { kind: "time", params: { now: 430, was: 435 } }, { kind: "joins" }, { kind: "leaves" }, { kind: "stop_moved" } ] } ] },
                     "MBC changes from Mon 4 Jan", "Start 7:10 AM (was 7:15 AM). 1 new student, 1 leaves, 1 stop moved." ],
    route_changed_now: [ { changes: [ { id: 1, trip: "MBC", from: "2027-01-04" } ], other: [ { kind: "joins" } ],
                           stops: [ { number: 4, next: true, kind: "moved", name: "Blk 63", at: 424, was: { name: "Blk 61" }, metres: 110 }, { number: 5, next: false, kind: "time", name: "Blk 70", at: 430, was_at: 425 } ] },
                         "Next stop moved", "Point 4: Blk 63, 110 m from Blk 61.\nPoint 5: Blk 70, now 7:10 AM (was 7:05 AM).\nAlso: 1 new student." ],
    route_reminder: [ { changes: [ { trip: "MBC", from: "2027-01-04", one_day: true, items: [ { kind: "time", params: { stop: 2, now: 440, was: 435 } }, { kind: "stop_added" }, { kind: "stop_added" } ] } ] },
                      "Changes start tomorrow", "MBC on Mon 4 Jan: 2 new stops, new times." ],
    bus_not_required: [ { child: "Ethan Tan", trip: "Route 4", at: 810 }, "Passenger change",
                        "Ethan Tan does not need the bus on Route 4 today, 1:30 PM (Bus Not Required from the parent)." ],
    connection_request: [ { from: "Tim", company: "SimpleDrive" }, "Connection request", "Tim from SimpleDrive wants to connect with you as a driver." ],
    connection_accepted: [ { company: "SimpleDrive" }, "Connection request",
                           "You accepted. You are now connected as a driver for SimpleDrive. Your trips will show on Drive once they assign you." ],
    connection_declined: [ {}, "Connection request", "You declined this request." ],
    connection_expired: [ { hours: 48 }, "Connection request", "This request was automatically declined after 48 hours without response." ],
    welcome: [ {}, "Welcome to Convoy", "You are all set. Transport companies connect with you using your mobile number, and their requests show here." ]
  }
  child = {
    near: [ { minutes: 8, stop: "Blk 11", route: "4", plate: "SBA1A" }, "Your bus is 8 min away", "Get ready at Blk 11. Look for Route 4, SBA1A." ],
    at_stop: [ { stop: "Blk 11", route: "4" }, "Your bus is at your stop", "Get on at Blk 11. Look for Route 4." ],
    late: [ { minutes: 5, session: "pm", at: 875 }, "Your bus is running 5 min late", "New drop-off time about 2:35 PM." ],
    change_today: [ { text: "Today a different bus." }, "Bus change today", "Today a different bus." ],
    coming_up: [ { when: "Tomorrow morning", title: "You will take a different bus", big: "PC1A", sub: "Instead of PC2B." }, "Coming up: tomorrow morning",
                 "You will take a different bus: PC1A. Instead of PC2B." ],
    notice: [ { company: "SimpleDrive", text: "No bus on Friday" }, "Notice from SimpleDrive", "No bus on Friday" ],
    parent_ok: [ { parent: "Rachel" }, "Rachel said OK", "No afternoon bus for you today. Rachel told the bus." ]
  }
  app = {
    school_started: [ { plate: "PC1A", route: "Route 4" }, "Morning trip started", "Bus PC1A left on Route 4." ],
    school_near: [ { plate: "PC1A", minutes: 9, stop: "Blk 11", child: "Ethan" }, "Bus PC1A is 9 min from Blk 11",
                   "The map is open now. Track the bus until Ethan is on board." ],
    school_late: [ { plate: "PC1A", minutes: 5, session: "am", at: 395, stop: "Blk 11" }, "Bus PC1A running 5 min late", "New pick-up ETA 6:35 AM at Blk 11." ],
    school_bus_change: [ { child: "Ethan", plate: "PC1A", was: "PC2B", relief: "Ali", session: "pm" }, "Different bus for Ethan today",
                         "Today PC1A instead of PC2B, with a relief driver, Ali. Drop-off time is the same." ],
    school_boarded: [ { child: "Ethan Tan", plate: "PC1A", place: "Blk 12", not_usual: "stop" }, "Ethan Tan boarded",
                      "Boarded Bus PC1A at Blk 12 (not the usual stop)." ],
    school_alighted: [ { child: "Ethan Tan", session: "am", place: "St. Stephen's" }, "Ethan Tan alighted", "Arrived at St. Stephen's." ],
    shuttle_route_changed: [ { changes: [ { trip: "MBC", from: "2027-01-04", one_day: false, items: [ { kind: "run", params: { now: 555, was: 540, direction: 1 } } ] } ] },
                             "MBC changes from Mon 4 Jan", "9:15 AM run (was 9:00 AM): Direction 1, 15 min later." ],
    school_route_changed: [ { changes: [ { child: "Ethan", route: "SSS AM 1", session: "pm", from: "2027-01-04", one_day: false, stop: "Blk 12", at: 870, was_stop: "Blk 9", was: nil, new: false } ] },
                            "Ethan's bus changes from Mon 4 Jan", "From Mon 4 Jan, Ethan is dropped off at 2:30 PM at Blk 12 (was Blk 9)." ],
    company_notice: [ { company: "SimpleDrive", text: "Road works" }, "Notice from SimpleDrive", "Road works" ],
    trip_notice: [ { trip: "MBC", text: "Road works" }, "Notice | MBC", "Road works" ],
    absence_recorded: [ { child: "Ethan Tan", dates: %w[2026-12-29 2026-12-30], reason: "Sick" }, "Bus not required recorded",
                        "Ethan Tan, Tue 29 Dec and Wed 30 Dec. Sick." ],
    issue_reported: [ { code: "IS-0001", category: "Bus late", child: "Ethan Tan", trip: "Pick-up", company: "SD" }, "Issue reported | IS-0001",
                      "Bus late | Ethan Tan | Pick-up. SD replies within 1 working day." ],
    bill_issued: [ { number: "SB1", period: "Jan 2027", total: "180.5", due: "2027-01-15" }, "Invoice SB1 issued", "Jan 2027 | S$180.50 | due 15 Jan." ],
    request_update: [ { child: "Lucas Tan", badge: "Waitlisted", line: "SD can't confirm a seat yet" }, "Lucas Tan | Waitlisted", "SD can't confirm a seat yet" ],
    child_signed_in: [ { child: "Ethan", device: "iPhone 14", by: "Rachel", by_you: false, moved_from: "iPad" }, "Ethan signed in",
                       "Child Login on an iPhone 14, by scanning Rachel's code. Ethan is now signed out on an iPad. Sign out from Household any time." ],
    child_signed_out: [ { child: "Ethan", device: nil }, "Ethan signed out",
                        "Another Child Login code was used on a phone, so Ethan is no longer signed in there. Let Ethan sign in again from Household if this was not expected." ],
    child_skip_request: [ { child: "Ethan", reason: "Not feeling well", leaves_at: 825 }, "Ethan asked to skip the afternoon bus today",
                          "Reason: Not feeling well. To confirm, set Bus Not Required for Ethan this afternoon (before the bus leaves school at 1:45 PM)." ],
    booking_confirmed: [ { number: "SD1", company: "SimpleDrive", date: "2026-12-31" }, "SD1 confirmed by SimpleDrive",
                         "The trip on Thu 31 Dec is confirmed. Bus and driver details show in the booking from the day before." ],
    booking_changed: [ { number: "SD1", title: "Zoo", company: "SimpleDrive" }, "Changes to SD1 Zoo",
                       "SimpleDrive changed the booking. Accept the changes or tell them why you can't." ],
    booking_declined: [ { number: "SD1", company: "SimpleDrive", date: "2026-12-31", reason: "No bus" }, "SD1 declined", "SimpleDrive declined the trip on Thu 31 Dec: No bus." ],
    booking_cancelled: [ { number: "SD1", company: "SimpleDrive", scope: "trip", date: "2026-12-31", fee: "50.0" }, "Cancellation confirmed | SD1",
                         "SimpleDrive cancelled the trip on Thu 31 Dec (cancellation fee S$50.00)." ],
    booking_cancel_declined: [ { number: "SD1", company: "SimpleDrive", scope: "booking" }, "Cancellation not accepted | SD1", "SimpleDrive kept the booking." ],
    invite_employer: [ { client: "Google", email: "a@google.com" }, "Google added you to its staff shuttle", "Matched by your work email a@google.com." ],
    invite_bookings: [ { client: "Google", email: "a@google.com" }, "Google invited you to book buses", "Matched by your work email a@google.com." ],
    invite_family: [ { by: "Rachel Tan", family: "Tan Family" }, "Rachel Tan invited you to the Tan Family", "Accept to share the Family's children, school bus and fees." ],
    shuttle_cancelled: [ { trip: "MBC", at: 450, day: "tomorrow", company: "SimpleDrive", direction: 1, next_at: 480, next_stop: "HarbourFront" }, "Shuttle cancelled",
                         "MBC 7:30 AM on tomorrow was cancelled by SimpleDrive. Next bus 8:00 AM from HarbourFront." ],
    shuttle_restored: [ { trip: "MBC", at: 450, day: "today" }, "Shuttle back on", "The 7:30 AM MBC shuttle today is back on." ],
    shuttle_bus_change: [ { trip: "MBC", at: 450, day: "today", plate: "PC1A", was: "PC2B", stop: "HarbourFront", stop_at: 460 }, "Different bus",
                          "Look for PC1A on the 7:30 AM MBC shuttle today instead of PC2B. It reaches HarbourFront at 7:40 AM." ],
    shuttle_no_service: [ { trip: "MBC", day: "tomorrow", reason: "Christmas Day", resumes_on: "2026-12-28" }, "No service tomorrow",
                          "No shuttle on MBC tomorrow (Christmas Day). Service resumes Mon 28 Dec." ],
    shuttle_usual_cancelled: [ { trip: "MBC", day: "today", was: 1095 }, "Your 6:15 PM bus is cancelled today", "MBC. Today only." ],
    shuttle_usual_moved: [ { trip: "MBC", day: "tomorrow", was: 1095, at: 1050 }, "Tomorrow your 6:15 PM bus leaves at 5:30 PM", "MBC. Tomorrow only." ],
    shuttle_times_changed: [ { trip: "MBC", day: "tomorrow", changes: [ { name: "Evening", minutes: -90, runs: [], cancelled: [ { usual_time: "07:30" } ] } ] },
                             "Shuttle times change tomorrow", "MBC. Evening buses leave 1 hour 30 min earlier. The 7:30 AM bus is cancelled." ],
    bus_changes: [ { changes: [ { trip: "MBC", scope: "one", date: "2026-12-31", at: 450, plate: "PC1A", was: "PC2B" } ] }, "Bus change: PC1A",
                   "On 31/12/2026, the 7:30 AM MBC shuttle runs on PC1A instead of PC2B." ]
  }

  { NotificationTexts::Driver => driver, NotificationTexts::Child => child, NotificationTexts::App => app }.each do |klass, cases|
    it "has a case for every sentence of #{klass}" do
      expect(cases.keys.map(&:to_s)).to match_array(klass.keys)
    end

    cases.each do |key, (params, title, body)|
      it("#{klass.name.demodulize} #{key}") { expect(text(klass, key, **params)).to eq([ title, body ]) }
    end
  end

  it "lists at most five changes in one line and counts the rest" do
    changes = Array.new(7) { |i| { trip: "T#{i}", scope: "one", day: "today", at: 450, plate: "PC1A" } }
    title, body = text(NotificationTexts::Driver, "bus_changes", changes:)
    expect(title).to eq("7 bus changes")
    expect(body.lines.size).to eq(6)
    expect(body).to end_with("and 2 more")
  end

  it "refuses an unknown sentence" do
    expect { text(NotificationTexts::App, "render") }.to raise_error(KeyError)
  end

  it "follows the reader's format on a line already saved, and keeps the words of a line saved as text" do
    line = AppNotification.new(kind: "school_late", text_key: "school_late", params: { "plate" => "PC1A", "minutes" => 5, "session" => "am", "at" => 395, "stop" => "Blk 11" })
    expect(Current.set(time_format: "24") { line.body }).to eq("New pick-up ETA 06:35 at Blk 11.")
    expect(Current.set(time_format: "12") { line.body }).to eq("New pick-up ETA 6:35 AM at Blk 11.")
    old = AppNotification.new(kind: "school_late", title: "Bus late", body: "New pick-up ETA 06:35.")
    expect(Current.set(time_format: "12") { [ old.title, old.body ] }).to eq([ "Bus late", "New pick-up ETA 06:35." ])
  end
end
