# The bus of every open Bus Service Request (V9-R7: bus_request_sessions), worked out now so the Requests lists of the
# sample schools show Bus Found, Different Bus, No Bus, Seat Freed... without waiting for the job. St. Stephen's gets one
# more change of address, to a block next to the child's own stop (Same Bus).
with_company("SD") do
  school = School.find_by!(name: "St. Stephen's School")
  address = "Blk 3 Lengkong Tiga"
  unless school.bus_requests.exists?(kind: "adr", address:)
    days = BusRequests::Days.new
    asked = school.bus_requests.where.not(school_rider_id: nil).select(:school_rider_id)
    stop = SchoolRouteStop.joins(route: :plan).where(school_plans: { id: school.plans.where(session: "am", in_use: true) }).order(:id).find_by(name: "Kembangan MRT")
    rider = stop&.lat && SchoolRider.of_school_on(school, Date.current).where(rid: stop.riders.pluck(:rid), am: true, pm: true).where.not(id: asked).order(:rid).first
    if rider
      req = school.bus_requests.create!(kind: "adr", source: "sample", submitted_at: 1.day.ago, school_rider: rider, child_name: rider.name, level: rider.grade,
                                        parent_name: rider.parent_name, parent_phone: rider.parent_contact, am: true, pm: true, current_fare: 420,
                                        effective_on: days.next_working(Date.current + 10), old_address: rider.address, address:, postal: "410003", lat: stop.lat + 0.001, lng: stop.lng + 0.0008)
      req.log!("Change of address requested in the Convoy App", by: "Parent", at: req.submitted_at)
    end
  end
end

Company.active.find_each do |company|
  ActsAsTenant.with_tenant(company) do
    Time.use_zone(company.timezone) do
      School.where(id: BusRequest.where(status: BusRequests::BusAnswers::PENDING).select(:school_id)).find_each { BusRequests::BusAnswers.new(it).refresh_pending }
    end
  end
end
