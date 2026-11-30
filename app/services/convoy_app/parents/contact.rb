# Convoy App › Contact (the HTML's contact page): the transport company of each riding child (ops phone and hours from
# Company Settings), today's crew of the children's buses (with phones; the HTML lists the attendants), the Report an
# Issue form options and the Family's latest reports. Every company read inside that company.
#   Contact.call(member:)
module ConvoyApp
  module Parents
    class Contact < ApplicationService
      RECENT = 5

      def initialize(member:)
        @household = member.household
      end

      def call
        kids = RiderRequest.kids(@household)
        by_company = kids.group_by(&:company)
        { companies: by_company.keys.map { company(it) },
          crew: by_company.flat_map { |c, list| Parents.within(c) { crew(list) } },
          form: { children: kids.uniq { it.dependant.id }.map { { dependant_id: it.dependant.id, name: it.dependant.name, company_id: it.company.id } },
                  trips: AppIssueReport::TRIPS.map { |v, l| { value: v, label: l } },
                  categories: AppIssueReport::CATEGORIES.map { |v, l| { value: v, label: l } } },
          recent: by_company.keys.flat_map { |c| Parents.within(c) { AppIssueReport.where(household_id: @household.id).order(created_at: :desc, id: :desc).limit(RECENT).map { Contact.report(it) } } }
                            .sort_by { [ it[:created_at], it[:id] ] }.reverse.first(RECENT) }
      end

      def self.phone(value) = value.presence && Phonelib.parse(value).then { |p| p.valid? ? p.international : value }

      def self.report(r)
        { id: r.id, code: r.code, child_name: r.child_name, trip: r.trip, trip_label: r.trip_label, category: r.category,
          category_label: r.category_label, details: r.details, photo: r.photo.present?, created_at: r.created_at }
      end

      private

      def company(c)
        name = c.short_name.presence || c.name
        Parents.company_json(c).merge(phone: self.class.phone(c.ops_phone), hours: c.ops_hours,
                                      text: "For anything about today's trip, call the office. The crew is reached through #{name} while driving.")
      end

      # The crew of each bus the children take today (driver and attendant per session), siblings on one bus listed once.
      def crew(list)
        today = Date.current
        rows = list.flat_map do |kid|
          fr = FamilyRider.find_by(family: kid.family, rid: kid.rider.rid) or next []
          ride = Ride.new(kid.dependant, fr)
          next [] unless ride.present? && ride.date == today

          ride.sessions.flat_map do |s|
            route = ride.place(s)&.dig(:route) or next []
            plate = ride.vehicle(route)&.plate
            ride.crew(route).map do |c|
              c.merge(session: s, plate:, label: [ plate, s == "am" ? "morning" : "afternoon" ].compact.join(" · "), children: [ kid.dependant.first_name ])
            end
          end
        end
        rows.group_by { [ it[:role], it[:name], it[:phone], it[:session] ] }.map do |_, same|
          same.first.merge(children: same.flat_map { it[:children] }.uniq)
        end
      end
    end
  end
end
