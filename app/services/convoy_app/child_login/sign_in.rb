# Child Sign-In on the child's phone: the scanned text → a child session. Refusals (422, code = the screen to show):
# code_not_recognised (not a Convoy code, unknown, or the child / Family is gone), code_expired (past 2 minutes, cancelled,
# or replaced by a newer code), code_used. The code is spent once even when two phones scan at the same moment.
# One phone per child: the child's session on another phone ends. One child per phone: another child's session on this
# phone ends (their adults are told). Every adult with rights on the child gets "[first] signed in". Returns [token, session].
module ConvoyApp
  module ChildLogin
    class SignIn < ApplicationService
      MESSAGES = {
        "not_recognised" => "This is not a Convoy sign-in code. Ask your parent to show a new one",
        "expired" => "This code has expired. Ask your parent to show a new one",
        "used" => "This code was already used. Ask your parent to show a new one"
      }.freeze

      def initialize(code:, device:)
        @code = code
        @device = device
      end

      def call
        row = ChildSignInCode.lookup(@code) or refuse!("not_recognised")
        @child = row.dependant
        refuse!("not_recognised") if @child.discarded? || @child.household.discarded?
        refuse!(row.refusal) if row.refusal

        token = nil
        ChildSession.transaction do
          @child.lock!
          refuse!(row.reload.refusal || "expired") unless row.spend!

          token = open_session(row)
        end
        [ token, @session ]
      rescue ActiveRecord::RecordNotUnique
        raise Error.new("Someone signed in on this phone at the same moment. Scan a new code", code: "try_again")
      end

      private

      def refuse!(why) = raise(Error.new(MESSAGES.fetch(why), code: "code_#{why}", field: :code))

      def open_session(row)
        digest = ChildSession.device_digest(@device.id)
        old = @child.child_session
        moved_from = old && old.device_digest != digest ? old.device_name : nil
        old&.destroy!
        other = ChildSession.includes(:dependant).find_by(device_digest: digest)
        other&.destroy!

        signer = row.household_member
        @session = ChildSession.new(dependant: @child, signed_in_by: signer, signed_in_by_name: signer&.name || "A parent", device_digest: digest,
                                    device_name: @device.name.to_s.strip.truncate(100).presence, platform: @device.platform)
        token = @session.assign_token
        @session.assign_pass_key
        @session.save!

        Alerts.safely { tell_signed_in(signer, moved_from) }
        Alerts.safely { tell_replaced(other) } if other
        token
      end

      def tell_signed_in(signer, moved_from)
        managers = ChildLogin.managers(@child)
        params = { child: @child.first_name, device: @session.device_name, by: signer&.first_name, moved_from: }
        rows = managers.map do |m|
          { app_account_id: m.app_account_id, kind: "child_signed_in", text_key: "child_signed_in", params: params.merge(by_you: m.id == signer&.id),
            dedupe_key: "child_signed_in:#{@session.id}", dependant_id: @child.id, target: "child_login", target_id: @child.id }
        end
        Alerts.write(rows)
        Realtime.child_login_changed(managers.map(&:app_account_id), @child.id)
      end

      # Another child was signed in on this phone (one child per phone): their adults learn why it ended.
      def tell_replaced(other)
        child = other.dependant
        managers = ChildLogin.managers(child)
        Alerts.write(Alerts.rows_for(managers.map(&:app_account_id),
                                     kind: "child_signed_out", text_key: "child_signed_out",
                                     params: { child: child.first_name, device: other.device_name },
                                     dedupe_key: "child_signed_out:#{other.id}", dependant_id: child.id, target: "child_login", target_id: child.id))
        Realtime.child_login_changed(managers.map(&:app_account_id), child.id)
      end
    end
  end
end
