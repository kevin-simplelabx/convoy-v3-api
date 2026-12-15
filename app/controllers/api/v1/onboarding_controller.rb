# New company onboarding: the menu tour flag and the Get Started checklist (done flags worked out from the company's data).
module Api
  module V1
    class OnboardingController < BaseController
      before_action { authorize :onboarding, "#{action_name}?" }

      # GET /onboarding
      def show
        render_state
      end

      # POST /onboarding/tour_done — finished or skipped, for the whole company.
      def tour_done
        current_company.update!(tour_done_at: Time.current) if current_company.tour_done_at.nil?
        render_state
      end

      # POST /onboarding/hide — this user hides the checklist card.
      def hide
        current_user.update_column(:get_started_hidden_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
        render_state
      end

      # POST /onboarding/show — brings the card back (account menu > Get Started Checklist).
      def reveal
        current_user.update_column(:get_started_hidden_at, nil) # rubocop:disable Rails/SkipsModelValidations
        render_state
      end

      # POST /onboarding/pay_samples — the sample rate plan and pay scheme become the company's own (nothing added twice).
      def pay_samples
        out = Pay::Samples.call(company: current_company, user: current_user)
        render json: { data: state.merge(samples: { created: out[:created], rate_plan: { id: out[:rate_plan].id, name: out[:rate_plan].name },
                                                    scheme: { id: out[:scheme].id, name: out[:scheme].name } }) },
               status: out[:created].any? ? :created : :ok
      end

      private

      def state
        raise ActiveRecord::RecordNotFound, "Pick a company first" unless current_company

        Onboarding::Checklist.call(company: current_company, user: current_user)
      end

      def render_state = render(json: { data: state })
    end
  end
end
