# Set Up School Bus › Next / Skip of one step (prototype sbwNext). Next checks the step's answers, then in one
# transaction: step 1 creates or updates the school (placed by OneMap when the postal code is found; a code that is not
# found does not stop the setup), the step is written and locked, and every earlier step that waited for the calendar is
# written once the calendar is locked. Skip (steps 2 to 6) only keeps the answers. The setup is finished once all six
# steps are done. Returns [wizard, warning].
module SchoolSetup
  class WizardStep < ApplicationService
    NOT_FOUND = "The postal code was not found on the map. Check it later in Schools".freeze

    def initialize(school:, step:, answers:, user:, skip: false, today: Date.current)
      @school = school
      @n = step.to_i
      @answers = answers
      @user = user
      @skip = skip
      @today = today
    end

    def call
      raise Error.new("Pick a step from 1 to 6", field: :number) unless SchoolSetupWizard::NUMBERS.include?(@n)
      raise Error, "The School step cannot be skipped. Fill it in" if @skip && @n == 1
      raise Error, "Start with the School step" if @school.new_record? && @n != 1

      warning = nil
      wizard = nil
      SchoolSetupWizard.transaction do
        wizard = (@school.persisted? && SchoolSetupWizard.lock.find_by(school: @school)) || SchoolSetupWizard.new(school: @school, started_by: @user, answers: Defaults.start(today: @today).as_json)
        a = wizard.answers.merge(@answers)
        unless @skip
          message, field = Answers.problem(@n, a, today: @today)
          raise Error.new(message, details: { step: @n }, field: "answers.#{field}") if message
        end
        warning = place!(a) if @n == 1
        wizard.answers = a
        wizard.updated_by = @user
        progress!(wizard, a)
      end
      [ wizard, warning ]
    rescue ActiveRecord::RecordInvalid => e
      raise Error.for(e.record, prefix: "answers")
    end

    private

    def progress!(wizard, answers)
      done = wizard.done_steps.dup
      saved = wizard.saved_steps.dup
      rewrite = saved.dup
      if @skip
        done.delete(@n)
      else
        done |= [ @n ]
        saved.delete(@n)
      end
      wizard.save! if wizard.new_record?
      writer = WizardWriter.new(wizard, answers, user: @user, rewrite:, today: @today)
      SchoolSetupWizard::NUMBERS.each do |k|
        next unless done.include?(k) && saved.exclude?(k)

        wizard.saved_steps = saved
        next unless writer.write(k)

        saved |= [ k ]
        rewrite |= [ k ]
        saved -= SchoolSetupWizard::NEEDS_CALENDAR if k == 2 # the times, fares and sign-up follow the calendar: written again
      end
      wizard.assign_attributes(done_steps: done.sort, saved_steps: saved.sort, step: next_step(done))
      wizard.finished_at ||= Time.current if SchoolSetupWizard::NUMBERS.all? { done.include?(it) }
      wizard.save!
    end

    # Continue Setup opens the next step, or after the last one the first step still to do.
    def next_step(done) = @n < 6 ? @n + 1 : SchoolSetupWizard::NUMBERS.find { done.exclude?(it) } || 6

    # Step 1: the school record. Returns the warning to show, or nil.
    def place!(a)
      postal = a["postal"].to_s.gsub(/\s/, "")
      attrs = { name: a["name"].to_s.strip, address: a["address"].to_s.strip.presence, postal: postal.presence }
      warning = nil
      if postal.blank?
        attrs.merge!(lat: nil, lng: nil)
      elsif @school.new_record? || @school.postal != postal || @school.lat.nil?
        point = lookup(postal)
        warning = NOT_FOUND unless point
        attrs.merge!(lat: point&.dig(:lat), lng: point&.dig(:lng), address: attrs[:address] || point&.dig(:address))
      end
      @school.update!(attrs)
      warning
    end

    def lookup(postal)
      Geo::OneMap.lookup(postal)
    rescue Geo::OneMap::Unavailable
      nil
    end
  end
end
