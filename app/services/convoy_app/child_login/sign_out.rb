# Household > child > Sign Out (an adult with rights): the child's session ends at once (next call 401, WebSocket closed,
# boarding passes of that phone refused) and any open code dies. Nothing to end = no error (another adult was quicker).
module ConvoyApp
  module ChildLogin
    class SignOut < ApplicationService
      def initialize(dependant:)
        @dependant = dependant
      end

      def call
        @dependant.with_lock do
          ChildLogin.end_all([ @dependant.id ])
        end
        Realtime.child_login_changed(ChildLogin.managers(@dependant).map(&:app_account_id), @dependant.id)
      end
    end
  end
end
