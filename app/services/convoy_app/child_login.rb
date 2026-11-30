# Convoy App Child Login (WIP D2, notes app-child-sign-in / app-child-account): an older child signs in on their own phone by
# scanning a code on a parent's phone, and sees only their own bus (child mode, /app/child/*).
#   IssueCode / CancelCode  parent: Let [first] Sign In (2-minute, single-use QR) / Cancel
#   SignIn                  child's phone: code → child session (token scope "child") + boarding pass key; alert to the adults
#   SignOut                 parent: ends the child's session at once
#   Pass                    the rotating boarding pass (TOTP-style, checked by the server; Driver scan comes with B10)
# Rights on a child: an active adult who is Mother / Father, the Family Admin, or switched on as that child's guardian
# (decision 2026-11-30). Threat model: .notes/decisions.md 2026-11-30 + .notes/domains/convoy-app.md § Child Login.
module ConvoyApp
  module ChildLogin
    module_function

    def rights?(member, dependant)
      return false unless member&.active? && dependant.household_id == member.household_id

      member.parent? || member.admin? || dependant.dependant_guardians.any? { it.household_member_id == member.id }
    end

    # The active adults with rights on the child (they get the alerts and may sign the child out).
    def managers(dependant)
      HouseholdMember.active.where(household_id: dependant.household_id).where.not(app_account_id: nil).includes(:app_account).to_a
                     .select { rights?(it, dependant) }
    end

    # Child Login line per child: { dependant_id => { state: off | waiting | signed_in, device:, since: } } (one query each).
    def states(dependant_ids)
      sessions = ChildSession.where(dependant_id: dependant_ids).index_by(&:dependant_id)
      waiting = ChildSignInCode.live.where(dependant_id: dependant_ids).distinct.pluck(:dependant_id).to_set
      dependant_ids.index_with do |id|
        s = sessions[id]
        if s then { state: "signed_in", device: device_label(s), since: s.created_at.iso8601 }
        elsif waiting.include?(id) then { state: "waiting", device: nil, since: nil }
        else { state: "off", device: nil, since: nil }
        end
      end
    end

    def device_label(session) = session.device_name.presence || "their phone"

    # "an iPhone 13" / "a Pixel 8" / "a phone" (alert wording).
    def with_article(name)
      return "a phone" if name.blank?

      "#{name.match?(/\A[aeiou]/i) ? 'an' : 'a'} #{name}"
    end

    # Ends the children's sessions (Family deleted, child removed).
    def end_all(dependant_ids)
      ChildSession.where(dependant_id: dependant_ids).find_each(&:destroy!)
      ChildSignInCode.unspent.where(dependant_id: dependant_ids).update_all(cancelled_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
