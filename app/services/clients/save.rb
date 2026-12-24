# Managed Clients > New Managed Client / Edit Details. Besides the client's own fields, a company client can be a
# School Bus school (school_id: the school is linked to this client) and pick that school's calendar
# (school_calendar_id: school holidays stop its buses). Individuals and transport companies have no school.
module Clients
  class Save < ApplicationService
    def initialize(params:, client: Client.new)
      @client = client
      @params = params
    end

    def call
      Client.transaction do
        @client.assign_attributes(@params.except(:school_id, :school_calendar_id))
        check_name!
        new_client = @client.new_record?
        @client.save!
        ClientBillingContact.start_with_contact!(@client, @client) if new_client
        link_school if @params.key?(:school_id) || !@client.company?
      end
      @client
    rescue ActiveRecord::RecordNotUnique
      # Two saves of the same name at once: the unique index stops the second; answer as for any duplicate.
      check_name!
      raise
    end

    private

    # client_exists (V8-B7): the name is compared without capitals and outer spaces (normalizes squishes it); details.client
    # lets the screen offer Use This Client. Individuals may share a name.
    def check_name!
      return unless @client.managed? && !@client.individual? && @client.name.present?

      same = Client.kept.managed.where.not(kind: "individual").where.not(id: @client.id).find_by("lower(name) = lower(?)", @client.name)
      return unless same

      message = if @client.new_record?
        "#{same.name} (#{same.code}) is already one of your clients, so it was not added again. Use this client, or enter a different name."
      else
        "#{same.name} (#{same.code}) is already one of your clients, so the name was not changed. Enter a different name."
      end
      raise Error.new(message, code: "client_exists", field: :name, details: { client: { id: same.id, code: same.code, name: same.name } })
    end

    def link_school
      school = @client.company? && @params[:school_id].present? ? School.find(@params[:school_id]) : nil
      School.where(client_id: @client.id).where.not(id: school&.id).update_all(client_id: nil) # rubocop:disable Rails/SkipsModelValidations
      return unless school
      raise Error.new("#{school.name} is already linked to #{school.client.name}. Pick another school", field: :school_id) if school.client && school.client_id != @client.id
      if (site = ClientSite.find_by(school_id: school.id))
        raise Error.new("#{school.name} is already linked to the site #{site.name} of #{site.client.name}. Pick another school", field: :school_id)
      end

      school.client = @client
      school.calendar = calendar if @params.key?(:school_calendar_id)
      school.save!
    end

    def calendar
      return nil if @params[:school_calendar_id].blank?

      Calendar.kept.school.find_by(id: @params[:school_calendar_id]) || raise(Error.new("Pick a school calendar from the list", field: :school_calendar_id))
    end
  end
end
