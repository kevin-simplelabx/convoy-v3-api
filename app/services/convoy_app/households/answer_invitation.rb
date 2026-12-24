# Accept / Not Me on a Family invite (Manual Invite): accepting puts the person in the Family; Not Me declines. One Family per
# account, so accepting while already in one is refused.
module ConvoyApp
  module Households
    class AnswerInvitation < ApplicationService
      def initialize(member:, accept:)
        @member = member
        @accept = accept
      end

      def call
        raise Error.new("This invite was already answered", code: "already_answered") unless @member.invited?
        raise Error.new("This Family no longer exists. Ask the Family for a new invite", code: "family_gone") if @member.household.discarded?

        @accept ? accept : @member.update!(status: :declined)
        @member
      end

      private

      def accept
        raise Error.new("You are already in a Family. Leave it first to join another", code: "already_in_family") if @member.app_account.household_member

        @member.update!(status: :active, joined_at: Time.current)
      rescue ActiveRecord::RecordNotUnique
        raise Error.new("You are already in a Family. Leave it first to join another", code: "already_in_family")
      end
    end
  end
end
