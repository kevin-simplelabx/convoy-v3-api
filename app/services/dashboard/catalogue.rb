# The Dashboard's cards (prototype Company Dashboard.dc.html W / SZ / SEC): section, title, icon, the page it opens,
# default size in grid cells (8 columns, rows of 150 px), and who may see it (prototype logic/dash-roles.js NEED: any
# one of the permissions; nil = everyone with the Dashboard). A grid has up to 6 pages.
module Dashboard
  module Catalogue
    module_function

    COLS = 8
    MAX_PAGES = 6

    SECTIONS = [ { key: "ops", title: "Operations" }, { key: "sch", title: "School Bus" }, { key: "fleet", title: "Fleet and People" },
                 { key: "hr", title: "Driver Pay" }, { key: "money", title: "Money" }, { key: "cl", title: "Clients" } ].freeze

    OPS = %i[vehicles plans].freeze
    FIN = %i[finance finview].freeze

    # key => [section, title, icon, page, link label, [cols, rows], permissions (any of; nil = everyone)]
    WIDGETS = {
      "otp" => [ "ops", "On-Time Starts", "schedule", "opsctl", "Ops Overview", [ 4, 2 ], nil ],
      "late" => [ "ops", "Late Starts and Missed Pick-ups", "running_with_errors", "opsctl", "Ops Overview", [ 2, 2 ], %i[vehicles plans planview] ],
      "today" => [ "ops", "Trips", "assignment", "trips", "Trips", [ 2, 2 ], nil ],
      "unas" => [ "ops", "Unassigned Trips", "assignment_late", "scheduler", "Scheduler", [ 2, 2 ], %i[vehicles] ],
      "alerts" => [ "ops", "Open Ops Overview Alerts", "notification_important", "opsctl", "Ops Overview", [ 2, 2 ], OPS ],
      "compl" => [ "ops", "Complaints and Incidents", "report", "triphist", "Trip History", [ 2, 1 ], OPS ],
      "bkreq" => [ "ops", "Booking Requests", "inbox", "bookings", "Bookings", [ 2, 2 ], %i[vehicles] ],
      "schs" => [ "sch", "Riders by School", "school", "schools", "Schools", [ 4, 2 ], %i[plans planview schools finance finview] ],
      "schreq" => [ "sch", "School Bus Requests", "how_to_reg", "applications", "Requests", [ 2, 2 ], %i[plans schools finance] ],
      "schplan" => [ "sch", "Route Plans", "alt_route", "plans", "Route Plans", [ 4, 2 ], %i[plans planview] ],
      "libreq" => [ "sch", "New Stops to Check", "add_location_alt", "library", "Stop Library", [ 2, 2 ], %i[library] ],
      "util" => [ "fleet", "Fleet Utilisation", "speed", "vehicles", "Vehicles", [ 4, 2 ], nil ],
      "off" => [ "fleet", "Vehicles Off the Road", "car_repair", "vehicles", "Vehicles", [ 2, 2 ], %i[vehicles] ],
      "docs" => [ "fleet", "Documents Expiring", "event_busy", "vehicles", "Vehicles", [ 2, 2 ], %i[vehicles] ],
      "maint" => [ "fleet", "Workshop Visits", "build", "maint", "Maintenance", [ 2, 2 ], %i[vehicles] ],
      "fuel" => [ "fleet", "Fuel and Energy to Check", "local_gas_station", "fuel", "Fuel & Energy", [ 2, 2 ], %i[vehicles] ],
      "duty" => [ "fleet", "Drivers", "badge", "drivers", "Drivers", [ 2, 2 ], %i[vehicles hr] ],
      "away" => [ "fleet", "Drivers Away", "event_busy", "drivers", "Drivers", [ 2, 2 ], %i[vehicles hr] ],
      "noshow" => [ "fleet", "Driver No-Shows", "person_off", "drivers", "Drivers", [ 2, 2 ], %i[vehicles hr] ],
      "pay" => [ "hr", "Driver Pay to Confirm", "receipt_long", "payearn", "Earnings", [ 2, 2 ], %i[hr] ],
      "payset" => [ "hr", "Default Pay Scheme", "account_balance_wallet", "paydrv", "Driver Pay", [ 2, 2 ], %i[hr] ],
      "rev" => [ "money", "Revenue", "trending_up", "vehfin", "Vehicle Financials", [ 2, 2 ], %i[vehfin] ],
      "profit" => [ "money", "Fleet Profit", "savings", "vehfin", "Vehicle Financials", [ 4, 3 ], %i[vehfin] ],
      "topbot" => [ "money", "Vehicles by Profit", "leaderboard", "vehfin", "Vehicle Financials", [ 2, 3 ], %i[vehfin] ],
      "coll" => [ "money", "Collections", "request_quote", "cfcol", "Collections", [ 2, 2 ], FIN ],
      "cinv" => [ "money", "Client Invoices", "receipt_long", "cinv", "Client Invoices", [ 2, 2 ], FIN ],
      "opp" => [ "money", "Operator Payments", "payments", "cfpay", "Operator Payments", [ 2, 2 ], FIN ],
      "loans" => [ "money", "Loan Instalments", "account_balance", "vehfin", "Vehicle Financials", [ 2, 2 ], %i[vehfin] ],
      "clotp" => [ "cl", "On-Time Starts by Client", "corporate_fare", "clients", "Clients", [ 4, 2 ], nil ],
      "clrisk" => [ "cl", "Clients at Risk", "warning", "clients", "Clients", [ 2, 2 ], %i[vehicles plans finance finview] ]
    }.freeze

    # Cards with nothing behind them for a company with no school (prototype hideC)..
    SCHOOL_CARDS = %w[schs schreq schplan libreq coll].freeze

    # Which permission opens the page behind a card (prototype dash-roles.js PAGE); the card's Open button shows only then.
    PAGES = { "opsctl" => OPS, "trips" => %i[vehicles], "scheduler" => %i[vehicles], "bookings" => %i[vehicles], "vehicles" => %i[vehicles],
              "drivers" => %i[vehicles], "maint" => %i[vehicles], "fuel" => %i[vehicles], "vehfin" => %i[vehfin], "cfcol" => FIN, "cfpay" => FIN,
              "cinv" => FIN, "clients" => %i[vehicles users finance finview], "schools" => %i[schools], "dashboard" => %i[plans planview finance finview], "applications" => %i[plans schools finance],
              "plans" => %i[plans planview], "library" => %i[library], "payearn" => %i[hr], "paydrv" => %i[hr], "triphist" => %i[vehicles] }.freeze

    def need(key) = WIDGETS.fetch(key)[6]

    # May someone with these permissions see the card.
    def open_to?(key, perms)
      list = need(key)
      list.nil? || list.any? { perms.include?(it.to_s) }
    end

    # May this user see the card's figures (Convoy Admin views every card).
    def allowed?(user, key) = WIDGETS.key?(key) && (user.convoy_admin? || open_to?(key, user.effective_permissions))

    # The page behind the card opens for the user.
    def page_open?(user, page)
      list = PAGES[page] or return false
      user.convoy_admin? || list.any? { user.can?(it) }
    end

    # The cards of a view (Dashboard::View), with their default size; locked = the role's card the viewer may not see.
    def for(view)
      view.keys.map do |k|
        section, title, icon, page, link, size, = WIDGETS[k]
        { key: k, section:, title:, icon:, page:, link:, cols: size[0], rows: size[1], locked: view.locked?(k),
          can_open: page_open?(view.viewer, page) }
      end
    end

    def size(key) = WIDGETS.fetch(key)[5]

    # Places [key, cols, rows] items left to right, top to bottom on an 8-column grid.
    def pack(items)
      x = y = row_h = 0
      items.map do |key, cols, rows|
        if x + cols > COLS
          y += row_h
          x = row_h = 0
        end
        item = { "widget" => key, "x" => x, "y" => y, "cols" => cols, "rows" => rows }
        x += cols
        row_h = [ row_h, rows ].max
        item
      end
    end
  end
end
