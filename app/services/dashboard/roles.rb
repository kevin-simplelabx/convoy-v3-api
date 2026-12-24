# Dashboard by role (V7-C2, prototype logic/dash-roles.js): which role a user is, the role's standard start
# (config/presets/dashboard_roles.yml, or built from the permissions for "custom"), and the layout a role starts with in
# a company (its own version in dashboard_role_layouts, else the standard one), cut to the cards a view may show.
module Dashboard
  module Roles
    module_function

    STANDARD = YAML.load_file(Rails.root.join("config/presets/dashboard_roles.yml"), aliases: true).freeze
    # View As and Customise for a role: every ready-made role but Super Admin and Admin (they see everything).
    VIEWABLE = (User::ROLE_PRESETS.map { it[:id] } - %w[owner admin]).freeze

    # A person with their own mix of permissions: every card their permissions open, the ones that need action first.
    CUSTOM_ORDER = %w[alerts unas bkreq late schreq schs schplan libreq off docs maint fuel away duty noshow pay payset cinv coll opp
                      loans profit topbot rev clrisk].freeze
    CUSTOM_MORE = %w[today otp util].freeze
    CUSTOM_SIZES = { "schs" => [ 4, 2 ], "schplan" => [ 4, 2 ], "profit" => [ 4, 3 ], "topbot" => [ 2, 3 ], "otp" => [ 4, 2 ], "util" => [ 4, 2 ] }.freeze

    def preset(id) = User::ROLE_PRESETS.find { it[:id] == id }

    # owner (Super Admin, also a Convoy Admin looking at a company), admin, a ready-made role, else custom.
    def role_of(user)
      return "owner" if user.convoy_admin? || user.owner?

      user.role_preset&.dig(:id) || "custom"
    end

    def name_of(role) = role == "custom" ? "Custom" : preset(role)&.dig(:name)

    # The permissions of a role (custom: the person's own).
    def perms_of(role, user)
      return User::PERMISSIONS if user.convoy_admin? && role == "owner"

      role == "custom" ? user.effective_permissions : preset(role).fetch(:permissions)
    end

    # The standard start of a role, cut to the cards the view shows and then placed on the grid:
    # { "period", "pages" => [{ "name", "items" => [{ widget, x, y, cols, rows }] }] }.
    def standard(role, perms, view = nil)
      base = STANDARD[role] || custom(perms)
      pages = base["pages"].map do |p|
        items = sized(p["items"]).select { |key, *| view.nil? || view.shows?(key) }
        { "name" => p["name"], "items" => Catalogue.pack(items) }
      end
      { "period" => base["period"], "pages" => pages }
    end

    def custom(perms)
      first = CUSTOM_ORDER.select { Catalogue::WIDGETS.key?(it) && Catalogue.open_to?(it, perms) }
      more = first.empty? || perms.intersect?(%w[vehicles plans planview]) ? CUSTOM_MORE : []
      { "period" => "d7", "pages" => [ { "name" => "Overview", "items" => (first + more).map { |k| CUSTOM_SIZES[k] ? [ k, *CUSTOM_SIZES[k] ] : k } } ] }
    end

    # [key, cols, rows] for each item; unknown cards are dropped.
    def sized(items)
      items.filter_map do |it|
        key, cols, rows = Array(it)
        next unless Catalogue::WIDGETS.key?(key)

        size = Catalogue.size(key)
        [ key, cols || size[0], rows || size[1] ]
      end
    end

    # What the view's role starts with in this company: { period, pages (cut to the view), saved (the company's own
    # version), updated_at, updated_by }.
    def start(view, record = DashboardRoleLayout.includes(:updated_by).find_by(role: view.role))
      base = record ? { "period" => record.period, "pages" => record.pages } : standard(view.role, view.perms, view)
      { "period" => base["period"], "pages" => cut(base["pages"], view), "saved" => record.present?,
        "updated_at" => record&.updated_at, "updated_by" => record&.updated_by&.shown_name }
    end

    # Pages cut to the cards the view shows (no empty page; at least one).
    def cut(pages, view)
      list = Array(pages).filter_map do |p|
        items = Array(p["items"]).select { view.shows?(it["widget"]) }.map { it.merge("locked" => view.locked?(it["widget"])) }
        { "name" => p["name"], "items" => items } if items.any?
      end
      list.presence || [ { "name" => "Overview", "items" => [] } ]
    end
  end
end
