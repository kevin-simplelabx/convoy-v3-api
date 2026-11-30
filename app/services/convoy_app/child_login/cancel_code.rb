# Cancel on the QR screen: the open code no longer signs anyone in (a scan answers "expired").
module ConvoyApp
  module ChildLogin
    class CancelCode < ApplicationService
      def initialize(dependant:)
        @dependant = dependant
      end

      def call
        @dependant.child_sign_in_codes.unspent.update_all(cancelled_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end
end
