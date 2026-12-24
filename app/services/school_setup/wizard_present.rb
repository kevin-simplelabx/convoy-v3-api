# Set Up School Bus: the setup of a school as the screens need it (steps with done / saved / waiting for the calendar,
# the answers to fill the screens again, Bills Sent and whether this person may write the money steps).
module SchoolSetup
  module WizardPresent
    module_function

    def call(wizard, can_money:, warning: nil, next_step: nil)
      year = wizard.academic_year
      {
        school_id: wizard.school_id, school_name: wizard.school.name, academic_year_id: year&.id, year: year&.key,
        step: wizard.step, next_step: next_step || wizard.step, done: wizard.done_steps.size, total: SchoolSetupWizard::STEPS.size,
        done_steps: wizard.done_steps, saved_steps: wizard.saved_steps, finished: wizard.finished?, finished_at: wizard.finished_at,
        hidden: wizard.hidden?, steps: steps(wizard), answers: wizard.answers, bills_sent: Defaults.bills_sent(wizard.school), can_money:,
        warning:, started_by: wizard.started_by&.name, updated_by: wizard.updated_by&.name, updated_at: wizard.updated_at
      }
    end

    def steps(wizard)
      SchoolSetupWizard::STEPS.each.with_index(1).map do |(key, label), n|
        done = wizard.done?(n)
        saved = wizard.saved?(n)
        { number: n, key:, label:, done:, saved:, waiting_for_calendar: done && !saved && SchoolSetupWizard::NEEDS_CALENDAR.include?(n) }
      end
    end
  end
end
