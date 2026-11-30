# A parent saved a child with a school name that is not on Convoy's list: one ask under the name's Schools to Check row
# (once per child and row), the row's shown name = the spelling typed most (newest on a tie), Last added = now.
module SchoolChecks
  class Ask < ApplicationService
    def initialize(check:, name:, dependant:, account: nil)
      @check = check
      @name = name
      @dependant = dependant
      @account = account
    end

    def call
      ask = SchoolCheckAsk.create_or_find_by!(school_check: @check, dependant: @dependant) do |a|
        a.assign_attributes(name: @name, app_account: @account, household_id: @dependant.household_id, created_at: Time.current)
      end
      return @check unless ask.previously_new_record?

      @check.reload.update!(name: most_typed, last_asked_at: ask.created_at)
      @check
    end

    private

    def most_typed
      SchoolCheckAsk.where(school_check_id: @check.id).group(:name).order(Arel.sql("COUNT(*) DESC, MAX(created_at) DESC")).limit(1).pluck(:name).first
    end
  end
end
