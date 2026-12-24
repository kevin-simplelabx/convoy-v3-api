# School Bus › Set Up School Bus (V7-K1): the starting answers, step 1 (creates the school), Next / Skip of each step
# (saved and locked into the Year Setup tables), Close (keeps the answers) and Hide This. Writing needs the schools
# permission; Fares and Sign-up and Payment also need finance (they write Bus Fares and the Payment & Refund Policy).
module Api
  module V1
    class SchoolSetupWizardsController < BaseController
      MONEY_STEPS = [ 5, 6 ].freeze

      # GET /schools/setup_defaults[?first_day=YYYY-MM-DD] — answers that suit most primary schools, the MOE calendars,
      # Bills Sent and the lists; first_day works the sign-up dates out again for another first day of school.
      def defaults
        authorize School, :wizard?
        first = params[:first_day].present? ? Date.iso8601(params[:first_day]) : nil
        school = params[:school_id].present? ? policy_scope(School).find(params[:school_id]) : nil
        render json: { data: SchoolSetup::Defaults.call(first_day: first, school:) }
      rescue Date::Error
        raise ApplicationService::Error.new("The first day cannot be read. Enter it like 2027-01-04", field: :first_day)
      end

      # POST /schools/wizard { answers: { name, address, postal, sections, bus_bay, contact_name, contact_email } } — step 1.
      def create
        authorize School, :wizard?
        wizard, warning = SchoolSetup::WizardStep.call(school: School.new, step: 1, answers: answers, user: current_user)
        render json: { data: present(wizard, warning:) }, status: :created
      end

      # GET /schools/:school_id/wizard
      def show
        school = authorize find_school, :show?
        render json: { data: present(find_wizard(school)) }
      end

      # PUT /schools/:school_id/wizard/steps/:number { answers: { …the step's fields }, skip: false } — Next, or Skip.
      def step
        school = authorize find_school, :wizard?
        n = params[:number].to_i
        skip = ActiveModel::Type::Boolean.new.cast(params[:skip]) || false
        authorize school, :money_setup? if MONEY_STEPS.include?(n) && !skip
        find_wizard(school)
        wizard, warning = SchoolSetup::WizardStep.call(school:, step: n, answers:, user: current_user, skip:)
        render json: { data: present(wizard, warning:, next_step: n + 1) }
      end

      # PATCH /schools/:school_id/wizard { step, answers, hidden } — Close (the answers are kept, nothing is checked or
      # written) and Hide This / show again (Continue Setup on Schools and the School Bus Dashboard).
      def update
        school = authorize find_school, :wizard?
        wizard = find_wizard(school)
        wizard.answers = wizard.answers.merge(answers) if params.key?(:answers)
        wizard.step = params[:step].to_i if params.key?(:step) && SchoolSetupWizard::NUMBERS.include?(params[:step].to_i)
        wizard.hidden_at = ActiveModel::Type::Boolean.new.cast(params[:hidden]) ? (wizard.hidden_at || Time.current) : nil if params.key?(:hidden)
        wizard.updated_by = current_user
        wizard.save!
        render json: { data: present(wizard) }
      end

      private

      def find_school = policy_scope(School).find(params[:school_id])

      def find_wizard(school) = SchoolSetupWizard.includes(:academic_year, :started_by, :updated_by).find_by!(school:)

      def answers
        raw = params[:answers]
        raw.respond_to?(:permit) ? SchoolSetup::Answers.clean(raw.permit(*SchoolSetup::Answers::PERMIT)) : {}
      end

      def present(wizard, warning: nil, next_step: nil)
        SchoolSetup::WizardPresent.call(wizard, can_money: policy(wizard.school).money_setup?, warning:, next_step:)
      end
    end
  end
end
