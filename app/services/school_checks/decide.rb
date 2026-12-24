# Schools to Check › Decision (Convoy Admin): To Check, Added as New School (the name becomes a directory row everyone finds;
# its children move onto it), Same as a Listed School (listed school required; its children move to that school at once),
# Not a School (status only). A note can be saved alone. Changing a decision applies from then on: taking back Added as New
# hides the directory row it made from the search (children already on it keep it). Stamps Updated by / on every change.
module SchoolChecks
  class Decide < ApplicationService
    def initialize(check:, params:, actor:)
      @check = check
      @params = params.to_h.symbolize_keys
      @actor = actor
    end

    def call
      ApplicationRecord.transaction do
        @check.lock!
        decide(@params[:status].to_s) if @params.key?(:status)
        @check.note = @params[:note] if @params.key?(:note)
        @check.assign_attributes(decided_by: @actor, decided_at: Time.current)
        @check.save!
      end
      @check
    end

    private

    def decide(status)
      raise Error.new("Choose a decision for this school", details: { status: [ "is not a decision" ] }, field: :status) unless SchoolCheck.statuses.key?(status)

      own = own_row
      own.discard if own&.kept? && status != "added"
      case status
      when "added" then add
      when "same" then same(own)
      else @check.assign_attributes(status:, directory_school: nil)
      end
    end

    # The directory row this check made (Added as New), if any.
    def own_row
      row = @check.directory_school
      row if row&.source == "school_check" && row.name_key == @check.key
    end

    def add
      row = DirectorySchool.find_by(name_key: @check.key)
      if row.nil? then row = DirectorySchool.create!(name: @check.name, source: "school_check", created_by: @actor)
      elsif row.discarded? then row.undiscard!
      end
      @check.assign_attributes(status: "added", directory_school: row)
      SchoolChecks.move_children(@check, row)
    end

    def same(own)
      id = @params[:directory_school_id].presence || (@check.directory_school_id if @check.same?)
      row = DirectorySchool.kept.find_by(id:) if id
      raise Error.new("Choose the school in the MOE list that this one is (not itself)", details: { directory_school_id: [ "is not a listed school" ] }, field: :directory_school_id) if row.nil? || row == own

      @check.assign_attributes(status: "same", directory_school: row)
      SchoolChecks.move_children(@check, row)
    end
  end
end
