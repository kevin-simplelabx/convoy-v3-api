# Add a Child / edit one (Household › Children): name as on the birth certificate, date of birth, school (picked from the
# school search, or a name typed with Add "…"), level next year, gender, student id, photo and medical conditions. A typed
# name that is not on Convoy's list waits in Schools to Check (one ask per child); a name Convoy already matched is saved as
# that school. Bus service is applied for separately.
module ConvoyApp
  module Households
    class SaveDependant < ApplicationService
      FIELDS = %i[name birth_date level gender student_id medical_note photo].freeze

      def initialize(household:, params:, dependant: nil, account: nil)
        @household = household
        @dependant = dependant || household.dependants.build
        @params = params.to_h.symbolize_keys
        @account = account
      end

      def call
        attrs = @params.slice(*FIELDS)
        attrs[:remove_photo] = @params[:remove_photo] if @params.key?(:remove_photo)
        attrs[:medical_tags] = Array(@params[:medical_tags]).compact_blank.uniq if @params.key?(:medical_tags)
        @dependant.assign_attributes(attrs)
        set_school if @params.key?(:school_id) || @params.key?(:school_name)
        check!
        ApplicationRecord.transaction do
          @dependant.school_check ||= SchoolChecks.open_check(@pick.name) if @pick&.ask
          @dependant.save!
          SchoolChecks::Ask.call(check: @dependant.school_check, name: @pick.name, dependant: @dependant, account: @account) if @pick&.ask
        end
        @dependant
      end

      private

      # school_id of a directory school (from GET /app/schools; its name is used), or school_name as typed (Add "…").
      def set_school
        if @params[:school_id].present?
          row = DirectorySchool.kept.find_by(id: @params[:school_id]) or raise Error.new("Choose the school from the list, or type its name", field_code: "not_in_list", field: :school_id, details: { school_id: [ "is not a school on Convoy's list" ] })
          @dependant.assign_attributes(directory_school: row, school_check: nil, school_name: row.name)
        elsif @params[:school_name].to_s.squish.present?
          @pick = SchoolChecks.resolve(@params[:school_name])
          @dependant.assign_attributes(directory_school: @pick.directory_school, school_check: @pick.check, school_name: @pick.name)
        else
          @dependant.assign_attributes(directory_school: nil, school_check: nil, school_name: nil)
        end
      end

      def check!
        field, message = if @dependant.name.blank? then [ :name, "Enter the full name" ]
        elsif @dependant.birth_date.blank? then [ :birth_date, "Enter the date of birth" ]
        elsif @dependant.school_name.blank? then [ :school_id, "Choose the school" ]
        elsif @dependant.level.blank? then [ :level, "Choose the level" ]
        end
        raise Error.new(message, field_code: "required", field:, details: { field => [ message ] }) if field
      end
    end
  end
end
