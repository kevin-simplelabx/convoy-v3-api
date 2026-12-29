# Notices into the Convoy App inboxes, once each, when the notice is in force (a scheduled one when it starts): run by
# AppAlertsJob inside each company, and by Notices::Save for a notice that starts now. Per audience (V5-B3, Q7):
#   parents (School Bus)  every adult of the Families with a linked child at the school (or on the routes picked)
#   kids    (School Bus)  the signed-in children of those Families (child bell + push, Children.notice)
#   riders  (shuttle)     the client's staff riders whose Alert Settings for the route are on with Notices ticked and a ticked
#                         timing covered (not while Pause Alerts is set or the work email is overdue)
#   riders  (other trips) Passengers: the app accounts of the booking the trip came from (`trip_notice`, opens the booking)
# Trip Contact, Main Contractor and Name List parents are recorded only. App audiences always get an inbox row (child: bell); the
# phone is pushed only when Push is ticked (a Banner only notice is not pushed). A banner notice stays on Home until it ends (or
# is ended early). Then each push / SMS send is recorded (notice_deliveries: audience, delivered by the app or recorded only,
# how many) and the notice is marked app_sent_at.
module ConvoyApp
  module Alerts
    class Notices < ApplicationService
      def initialize(now: Time.current, notice: nil)
        @now = now
        @notice = notice
      end

      def call
        scope = @notice ? Notice.where(id: @notice.id) : Notice
        notices = scope.active_at(@now).where(app_sent_at: nil).includes(:route_targets, :runs, :school, trip: [ :client, { booking_trip: :booking } ]).to_a
        return 0 if notices.empty?

        @company = ActsAsTenant.current_tenant
        written = notices.sum { send_out(it) }
        Notice.where(id: notices.map(&:id)).update_all(app_sent_at: @now, updated_at: @now)
        written
      end

      private

      # { audience => people reached in the app } for one notice; records the sends.
      def send_out(notice)
        audiences = ::Notices::Audiences.for(notice)
        reached = notice.audiences.select { audiences.delivered?(it) }.index_with do |key|
          case [ audiences.group, key ]
          when %w[school_routes parents] then parents(notice)
          when %w[school_routes kids] then Children.notice(notice, school_kids(notice), @company)
          when %w[shuttle riders] then shuttle(notice)
          when %w[trip riders] then passengers(notice)
          else 0
          end
        end
        record(notice, audiences, reached)
        reached.values.sum
      end

      def record(notice, audiences, reached)
        rows = (notice.channels & %w[push sms]).product(notice.audiences).filter_map do |channel, key|
          next unless audiences.option(key)&.available?

          delivered = channel == "push" && audiences.delivered?(key)
          recipients = audiences.delivered?(key) ? reached[key] : audiences.phones(key).size
          { notice_id: notice.id, company_id: notice.company_id, channel:, audience: key, delivered:, recipients:, created_at: @now, updated_at: @now }
        end
        NoticeDelivery.insert_all(rows) if rows.any?
      end

      def school_kids(notice)
        return [] unless notice.school_id

        (@kids ||= {})[notice.id] ||= begin
          pairs = FamilyRider.where.not(dependant_id: nil).where(school_id: notice.school_id)
          pairs = pairs.where(rid: SchoolRouteRider.where(school_route_id: notice.route_targets.map(&:school_route_id)).select(:rid)) unless notice.all_runs?
          Alerts.kids(pairs.pluck(:school_id, :rid)).values
        end
      end

      def parents(notice)
        Alerts.write(school_kids(notice).flat_map do |kid|
          Alerts.rows_for(kid.account_ids, **base(notice, "company_notice", company: @company.name), kind: "school_notice", dependant_id: kid.dependant.id)
        end, push: notice.push?)
      end

      def shuttle(notice)
        trip = notice.trip
        riders = ClientRider.live.where(client_id: trip.client_id).to_a
        accounts = AppAccount.where(id: riders.map(&:app_account_id)).includes(:identities).index_by(&:id)
        saved = ShuttleAlertSetting.includes(:setting_runs).where(app_account_id: accounts.keys, trip_id: trip.id).index_by(&:app_account_id)
        usuals = ShuttleUsual.includes(PointsAtTripLine::RUN).where(app_account_id: accounts.keys, client_id: trip.client_id).index_by(&:app_account_id)
        Alerts.write(riders.filter_map do |rider|
          account = accounts[rider.app_account_id]
          next unless account && live?(account, rider)

          setting = Shuttles::AlertSettings.effective(account, trip, Shuttles::UsualOf.new(usuals[account.id]), saved: saved[account.id])
          next unless setting.enabled && setting.notices && (notice.all_runs? || notice.runs.any? { setting.run_ids.include?(it.trip_run_id) })

          base(notice, "trip_notice", trip: trip.title).merge(app_account_id: account.id, kind: "shuttle_notice", trip_id: trip.id,
                             target: "shuttle_route", target_id: rider.id)
        end, push: notice.push?)
      end

      # Passengers who booked in the app: the accounts the booking's own alerts go to (Alerts::Bookings#accounts).
      def passengers(notice)
        booking = notice.trip.booking_trip&.booking
        return 0 unless booking

        ids = Bookings.new(booking:, kind: "notice").accounts
        Alerts.write(Alerts.rows_for(ids, **base(notice, "trip_notice", trip: notice.trip.title), kind: "trip_notice", trip_id: notice.trip_id,
                                          target: "booking", target_id: booking.id), push: notice.push?)
      end

      # The rider's work email is verified within 12 months and Pause Alerts is not set.
      def live?(account, rider) = Shuttles.email_live?(account, rider) && Shuttles::AlertSettings.paused_until(account).nil?

      def base(notice, text_key, **params)
        { text_key:, params: { **params, text: notice.message }, company_id: @company.id, notice_id: notice.id, banner_until: notice.banner? ? notice.ends_at : nil,
          dedupe_key: "notice:#{notice.id}" }
      end
    end
  end
end
