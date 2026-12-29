# Child Account (V2 `v.kidAcct`): the child, Your Family (the adults who may sign the child out: Mother / Father, the Family
# Admin, the child's guardians; names, relationship and photo only, never phone / email / address), who signed the child in
# on this phone, the two notification switches (Bus Is Coming, Bus Changes: phone pop-ups only, the list keeps everything)
# and quiet time. No Sign Out for the child.
#   Account.new(session:).show / .update(params)
module ConvoyApp
  module Child
    class Account < ApplicationService
      SWITCHES = %i[notify_near notify_changes].freeze

      def initialize(session:)
        @session = session
        @child = session.dependant
      end

      def show
        parents = Child.parents(@child)
        signer = parents.find { it.id == @session.signed_in_by_id }
        { child: Home.child_json(@child), family: parents.map { member(it, signer) }, signed_in: signed_in(parents, signer),
          notifications: { notify_near: @session.notify_near, notify_changes: @session.notify_changes }, quiet_time: quiet_time,
          time_format: Child.rider(@child)&.company&.time_format || TimeText::DEFAULT }
      end

      def update(params)
        attrs = params.to_h.symbolize_keys.slice(*SWITCHES)
        attrs.each { |k, v| raise Error.new("Choose on or off for #{k.to_s.tr('_', ' ')}", field: k, details: { k => [ "must be true or false" ] }) unless [ true, false ].include?(v) }
        @session.update!(attrs)
        show
      end

      # 21:00 to 45 minutes before the next morning pick-up: { from, to, text }.
      def quiet_time
        pickup, format = Child.with_ride(@child) { |ride, company| [ ride.place("am")&.dig(:stop)&.scheduled_time, company.time_format ] }
        w = Child.quiet_window(pickup)
        from, to = w.values_at(:from, :to).map { TimeText.hm(it, format || TimeText::DEFAULT) }
        { from: Child.hm(w[:from]), to: Child.hm(w[:to]), text: "Quiet time #{from} to #{to} | Pop-ups still show, with no sound." }
      end

      private

      def member(m, signer)
        account = m.app_account
        { member_id: m.id, name: account.display_name, first_name: account.first_name, relationship: m.relationship || (m.admin? ? "Parent" : nil),
          photo: account.decorate.photo_info, signed_you_in: m == signer }
      end

      def signed_in(parents, signer)
        names = Child.first_names(parents)
        who = signer ? "#{signer.app_account.first_name} signed you in on this phone." : "Your parent signed you in on this phone."
        can = names.size > 1 ? "#{Child.and_list(names)} can sign you out" : "Only #{names.first || 'your parent'} can sign you out"
        { by: @session.signed_in_by_name, since: @session.created_at.iso8601, device: @session.device_name, text: "#{who} #{can}, from their Convoy app." }
      end
    end
  end
end
