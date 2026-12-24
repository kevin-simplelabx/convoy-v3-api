# Whose Dashboard is on screen (prototype Company Dashboard who()): the viewer's own (their role and permissions) or,
# with View As, a ready-made role (its permissions) looked at by someone who may manage users. A card shows when the
# role may see it (and it has something behind it); it is locked when the viewer may not see it, and then its figures
# are never worked out (Q16).
module Dashboard
  class View
    attr_reader :viewer, :role, :perms

    def initialize(viewer, as_role: nil)
      @viewer = viewer
      @as = as_role.presence
      if @as
        raise ApplicationService::Error.new("Pick one of the roles: #{Roles::VIEWABLE.join(', ')}", code: "unknown_role") unless Roles::VIEWABLE.include?(@as)
        unless self.class.may_view_as?(viewer)
          raise ApplicationService::Forbidden.new("Only people who may manage users can view another role's Dashboard", code: "forbidden")
        end
      end
      @role = @as || Roles.role_of(viewer)
      @perms = Roles.perms_of(@role, viewer)
    end

    # View As / Customise a role: Super Admin, Admin, anyone with the Users permission, and Convoy Admin (view only).
    def self.may_view_as?(user) = user.convoy_admin? || user.can?(:users)

    def as? = @as.present?
    def role_name = Roles.name_of(role)

    def shows?(key) = Catalogue::WIDGETS.key?(key) && Catalogue.open_to?(key, perms) && !hidden.include?(key)
    def locked?(key) = !Catalogue.allowed?(viewer, key)
    # Figures are worked out only for cards on this view that the viewer may see.
    def figures?(key) = shows?(key) && !locked?(key)
    def keys = Catalogue::WIDGETS.keys.select { shows?(it) }

    # School Bus cards of a company with no school.
    def hidden = @hidden ||= School.exists? ? [] : Catalogue::SCHOOL_CARDS
  end
end
