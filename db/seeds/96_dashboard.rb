# Dashboard: the dispatcher keeps a two-page layout (Operations first, Fleet on its own page); others see the default.
with_company("SD") do
  user = User.find_by!(email: "dispatch@simpledrive.sg")
  DashboardLayout.find_or_create_by!(user:) do |l|
    l.pages = [
      { "name" => "Today", "items" => [ { "widget" => "otp", "x" => 0, "y" => 0, "cols" => 4, "rows" => 2 },
                                        { "widget" => "late", "x" => 4, "y" => 0, "cols" => 2, "rows" => 2 },
                                        { "widget" => "unas", "x" => 6, "y" => 0, "cols" => 2, "rows" => 2 },
                                        { "widget" => "today", "x" => 0, "y" => 2, "cols" => 2, "rows" => 2 } ] },
      { "name" => "Fleet", "items" => [ { "widget" => "util", "x" => 0, "y" => 0, "cols" => 4, "rows" => 2 },
                                        { "widget" => "docs", "x" => 4, "y" => 0, "cols" => 2, "rows" => 2 },
                                        { "widget" => "off", "x" => 6, "y" => 0, "cols" => 2, "rows" => 2 } ] }
    ]
  end
end

# V7-C2: SimpleDrive changed what an Operations Manager starts with (View As > Customise): bookings and alerts first,
# Fleet on a second page; the other roles keep the standard start (config/presets/dashboard_roles.yml).
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  DashboardRoleLayout.find_or_create_by!(role: "opsmgr") do |l|
    l.period = "today"
    l.updated_by = ops
    l.pages = [
      { "name" => "Today", "items" => Dashboard::Catalogue.pack([ [ "bkreq", 2, 2 ], [ "alerts", 2, 2 ], [ "unas", 2, 2 ], [ "late", 2, 2 ],
                                                                  [ "schreq", 2, 2 ], [ "otp", 4, 2 ], [ "today", 2, 2 ] ]) },
      { "name" => "Fleet", "items" => Dashboard::Catalogue.pack([ [ "off", 2, 2 ], [ "maint", 2, 2 ], [ "away", 2, 2 ], [ "fuel", 2, 2 ] ]) }
    ]
  end
end
