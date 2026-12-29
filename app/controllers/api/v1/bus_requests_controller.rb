# School Bus › Bus Service Requests: a school's requests (New Service by academic year, Change of Address / Service, Stop
# Service), a request with its history, its buses on the map (move_check), Add Application, opening one (Under Review), Acknowledge / Move Answer Date for
# mid-year requests, Waitlist / Decline and Message (one or many).
module Api
  module V1
    class BusRequestsController < BaseController
      FILTERS = %i[status tag level session deadline check q page limit].freeze

      # GET /schools/:school_id/bus_requests?kind=new&academic_year_id=&status=&tag=&level=&session=&deadline=&q=&page=&limit=
      def index
        school = find_school
        authorize BusRequest
        years = school.academic_years.includes(:registration, :terms).to_a
        year = params[:academic_year_id].present? ? years.find { it.id == params[:academic_year_id].to_i } : BusRequests.default_year(years)
        raise ActiveRecord::RecordNotFound unless year || years.empty?

        out = BusRequests::Board.new(school, year:, years:, kind: params[:kind] || "new", filters: params.permit(*FILTERS).to_h.symbolize_keys).call
        render json: { data: out[:rows], meta: out[:meta] }
      end

      def show
        render json: { data: BusRequests.detail(authorize(find)), meta: { methods: SchoolBills::RecordPayment::METHODS } }
      end

      # GET /bus_requests/:id/move_check?session=AM|PM&date=&at[route_id]= — Review on Map: every bus of the session on the
      # date with its stops and times, or why it cannot; at = the place the office tries for the new stop on a route.
      def move_check
        req = authorize BusRequest.where(school: policy_scope(School)).find(params[:id])
        render_data BusRequests::MapReview.call(req, session: params[:session], date: params[:date], at: params[:at]), BusRequestMoveCheckBlueprint
      end

      # GET /bus_requests/alerts — the bell and the strip: requests that need someone across the schools the user opens.
      def alerts
        authorize BusRequest, :index?
        items = BusRequests::Alerts.new(policy_scope(School)).call
        render json: { data: items, meta: BusRequests::Alerts.summary(items) }
      end

      # GET /bus_requests/digest — the 08:00 email to School Bus admins as it would go today (recorded, not sent).
      def digest
        authorize BusRequest, :index?
        p = BusRequests::Digest.new(ActsAsTenant.current_tenant).preview
        render json: { data: { to: p[:to].map(&:name), subject: p[:subject], groups: p[:groups] } }
      end

      # POST /schools/:school_id/bus_requests { academic_year_id, child_name, parent_name, parent_phone, parent_email, level, address,
      #   postal, am, pm, start_on, fee_paid }
      def create
        school = find_school
        authorize BusRequest
        year = school.academic_years.find(params.require(:academic_year_id))
        req = BusRequests::Add.call(year, add_params, user: current_user)
        render json: { data: BusRequests.detail(find(req.id)) }, status: :created
      end

      # POST /bus_requests/:id/open — the first time a request is opened it is Under Review (mid-year ones wait for Acknowledge).
      def open
        req = authorize find, :update?
        if req.status == "Requested" && !BusRequests.mid?(req, BusRequests.mid_settings(req.academic_year))
          req.update!(status: "Under Review")
          req.log!("Opened by #{current_user.name}. Under review", by: current_user)
        end
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/acknowledge { answer_by, note }
      def acknowledge
        req = authorize find, :update?
        BusRequests::Acknowledge.call(req, answer_by: params[:answer_by], note: params[:note], user: current_user)
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/move_answer { answer_by, reason }
      def move_answer
        req = authorize find, :update?
        BusRequests::MoveAnswer.call(req, answer_by: params[:answer_by], reason: params[:reason], user: current_user)
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/accept { amount, reason, note, start_on, stop, pick: { AM: { route_id, place, stop_name }, PM: … }, tell: { driver_mode,
      #   driver_at, others_mode, others_at } } — Accept from Review on Map.
      def accept
        req = authorize find, :update?
        BusRequests::Accept.call([ req ], user: current_user, quote: params.permit(:amount, :note, :reason, :start_on).to_h.symbolize_keys, stop: params[:stop], **bus_params)
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/reoffer — a lapsed offer sent again (same quote and invoice number, new hours to pay).
      def reoffer
        req = authorize find, :update?
        BusRequests::Accept.call([ req ], user: current_user, reoffer: true)
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/record_payment { method } — Record First Invoice Paid: Active.
      def record_payment
        req = authorize find, :update?
        BusRequests::RecordPayment.call(req, method: params[:method], user: current_user)
        render json: { data: BusRequests.detail(find(req.id)), meta: { methods: SchoolBills::RecordPayment::METHODS } }
      end

      # POST /bus_requests/:id/confirm_change { amount, note, stop, reason, from, pick, tell } — Change of Address (stop needed) or Service;
      # Change the Fare when Not Agreed. reason: why the fare differs (the parent sees it); from: another start date; pick, tell: as accept.
      def confirm_change
        req = authorize find, :update?
        BusRequests::ConfirmChange.call(req, amount: params[:amount], note: params[:note], stop: params[:stop], reason: params[:reason], from: params[:from],
                                                user: current_user, **bus_params)
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/confirm_stop { last_on, note, tell }
      def confirm_stop
        req = authorize find, :update?
        BusRequests::ConfirmStop.call(req, last_on: params[:last_on], note: params[:note], user: current_user, tell: bus_params[:tell])
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/tell_now — Tell Now: the drivers and parents still waiting to hear about the change on the routes.
      def tell_now
        req = authorize find, :update?
        BusRequests::Telling.now!(req)
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/not_agreed { choice: keep | stop } — after the parent turned down a higher fare for a move.
      def not_agreed
        req = authorize find, :update?
        BusRequests::NotAgreed.call(req, choice: params[:choice], user: current_user)
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /bus_requests/:id/end_rider — End Rider / Remove from Rider List.
      def end_rider
        req = authorize find, :update?
        BusRequests::EndRider.call(req, user: current_user)
        render json: { data: BusRequests.detail(find(req.id)) }
      end

      # POST /schools/:school_id/bus_requests/accept { ids: [] } — accept many at their Bus Fares quotes, each on the best bus.
      # no_bus: accepted without a bus on these sessions (none can take the child).
      def accept_many
        accept = BusRequests::Accept.new(pick, user: current_user)
        list = accept.call
        render json: { data: { updated: list.size, no_bus: accept.no_bus.map { |r, sessions| { id: r.id, child_name: r.child_name, sessions: } } } }
      end

      # POST /schools/:school_id/bus_requests/decide { ids: [], to: Waitlisted | Declined, reason, note }
      def decide
        reqs = pick
        BusRequests::Decide.call(reqs, to: params[:to], reason: params[:reason], note: params[:note], user: current_user)
        render json: { data: { updated: reqs.size } }
      end

      # POST /schools/:school_id/bus_requests/message { ids: [], text }
      def message
        reqs = pick
        BusRequests::Message.call(reqs, text: params[:text], user: current_user)
        render json: { data: { updated: reqs.size } }
      end

      private

      def find_school = policy_scope(School).find(params[:school_id])

      def find(id = params[:id])
        BusRequest.where(school: policy_scope(School)).includes(:family, :school_rider, :events, :acked_by, :confirmed_by, :route_changes, { sessions: :picked_route }, :offer, { fare_offers: :offered_by }, :registration_bill, { first_bill: :payments },
                                                                answer_moves: :moved_by, academic_year: %i[registration terms])
                                .find(id)
      end

      def pick
        school = find_school
        authorize BusRequest, :update?
        ids = Array(params[:ids]).map(&:to_i).uniq
        raise ApplicationService::Error.new("Tick at least one request", field: :ids) if ids.empty?

        reqs = school.bus_requests.includes(:company, :events, :sessions, { first_bill: :payments }, :school_rider, :family, :household, :offer, academic_year: %i[registration terms])
                     .where(id: ids).order(:submitted_at, :id).to_a # who asked first takes the last seat
        raise ActiveRecord::RecordNotFound if reqs.size != ids.size

        reqs
      end

      # The bus picked per session and when to tell people (Review on Map).
      def bus_params
        bus = %i[route_id place stop_name]
        p = params.permit(pick: { AM: bus, PM: bus }, tell: TripPolicy::TELL)
        { pick: p[:pick]&.to_h, tell: p[:tell]&.to_h }
      end

      def add_params
        p = params.permit(:child_name, :parent_name, :parent_phone, :parent_email, :level, :address, :postal, :am, :pm, :start_on, :fee_paid)
                  .to_h.symbolize_keys
        %i[am pm fee_paid].each { p[it] = ActiveModel::Type::Boolean.new.cast(p[it]) if p.key?(it) }
        p
      end
    end
  end
end
