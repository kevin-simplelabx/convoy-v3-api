# Let [first] Sign In: a new QR code for the child (ChildSignInCode: 2 minutes, works once; the older open code dies).
# The parent's screen asks for a new one when it expires ("changes every 2 minutes"). Returns { qr, expires_at, expires_in }.
module ConvoyApp
  module ChildLogin
    class IssueCode < ApplicationService
      def initialize(member:, dependant:)
        @member = member
        @dependant = dependant
      end

      def call
        row, qr = @dependant.with_lock { ChildSignInCode.issue!(@dependant, @member) }
        { qr:, expires_at: row.expires_at.iso8601, expires_in: ChildSignInCode::TTL.to_i }
      end
    end
  end
end
