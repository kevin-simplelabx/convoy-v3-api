# Replacements: the Replace form (trip drawer: occurrence_id), Driver Away / Vehicle Down (vehicle panel: a date range
# on original_vehicle_id), the Replacements list, and a preview of what a replacement would do before saving.
module Api
  module V1
    class ReplacementsController < BaseController
      include WorkspaceWrites
      announces_saves :scheduler

      INCLUDES = [ :trip, :original_vehicle, :vehicle, :driver, :operator_driver, :created_by, { notifications: :sent_by } ].freeze
      FIELDS = %i[kind scope original_vehicle_id starts_on ends_on vehicle_id driver_id operator_driver_id driver_name
                  driver_phone handover_stop handover_time eta pay_split original_share arranged_by deduction premium reason].freeze

      # GET /replacements?from=&vehicle_id= — from 30 days ago by default, earliest first.
      def index
        authorize Replacement
        from = params[:from].present? ? Date.parse(params[:from]) : Date.current - 30
        scope = policy_scope(Replacement).where(ends_on: from..).includes(*INCLUDES).order(:starts_on, :created_at)
        scope = scope.where(original_vehicle_id: params[:vehicle_id]) if params[:vehicle_id].present?
        scope = scope.where(scope: params[:scope]) if params[:scope].present?
        render_page scope, ReplacementBlueprint, meta: { active: scope.where(ends_on: Date.current..).count }
      end

      def show
        render_data authorize(find), ReplacementBlueprint
      end

      # GET /replacements/preview?occurrence_id=&replacement[...] — runs touched, message, who gets the trip value, deduction, who would be notified.
      def preview
        authorize Replacement
        rep = Replacement.new(rep_params)
        occ = occurrence
        rep.attach_run(occ) if occ
        rep.validate
        affected = rep.original_vehicle_id ? Replacements::Affected.runs(rep) : TripOccurrence.none
        runs = affected.order(:starts_at).limit(200)
        d = rep.decorate
        render json: {
          data: {
            affected: runs.size, runs: runs.map { |o| { id: o.id, trip_label: o.trip_label, date: o.date, start_time: o.start_time_hm } },
            message: rep.original_vehicle_id ? d.wording.message : nil, pay_text: rep.original_vehicle_id ? d.pay_text : nil,
            operator: rep.original_vehicle&.operator&.slice(:id, :name), deduction_default: rep.original_vehicle_id ? d.default_deduction : 0,
            notify: Replacements::NotifyAudiences.call(affected), errors: rep.errors.full_messages
          }
        }
      end

      # POST { replacement: {...}, occurrence_id, lock_version, notify: { audiences: [guests, parents], channels: [email, push] } }
      def create
        rep = authorize Replacement.new
        save(rep, :created)
      end

      def update
        save(authorize(find), :ok)
      end

      # DELETE /replacements/:id — Use Regular Driver / the Undo of Replace. With { occurrence_id, lock_version } (the drawer's
      # run) it answers 409 when that run changed meanwhile, else 200 with the run's new version in meta.occurrence.
      def destroy
        rep = authorize(find)
        run = occurrence
        current!(run)
        Replacements::Remove.call(rep)
        return head :no_content unless run

        render json: { data: nil, meta: { occurrence: version_of(run) } }
      end

      private

      def find = policy_scope(Replacement).includes(*INCLUDES).find(params[:id])

      def occurrence = params[:occurrence_id].presence && policy_scope(TripOccurrence).find(params[:occurrence_id])

      # Undo / Redo: the run must still be at the version the Scheduler last got back for it.
      def current!(run)
        return unless run && params[:lock_version].present? && run.lock_version != params[:lock_version].to_i

        raise ActiveRecord::StaleObjectError.new(run, "update")
      end

      # The run's new version after the write (Sync moved it on), for the next action / Undo on it.
      def version_of(run)
        run = TripOccurrence.find_by(id: run.id, date: run.date)
        run && { id: run.id, date: run.date, lock_version: run.lock_version }
      end

      def rep_params = params.fetch(:replacement, {}).permit(*FIELDS)

      # With occurrence_id (the drawer's Replace): { lock_version } of that run is checked, and meta.occurrence has its new one.
      def save(rep, status)
        notify = params[:notify].presence && params.require(:notify).permit(audiences: [], channels: [])
        run = occurrence
        current!(run)
        Replacements::Save.call(replacement: rep, attributes: rep_params, user: current_user, occurrence: run, notify:)
        saved = policy_scope(Replacement).includes(*INCLUDES).find(rep.id)
        render json: { data: ReplacementBlueprint.render_as_hash(present(saved)), meta: run ? { occurrence: version_of(run) } : {} }, status:
      end
    end
  end
end
