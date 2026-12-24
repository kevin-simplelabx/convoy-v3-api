# Add or rename an End Customer on a main contractor's list. A name already on the list (capitals and outer spaces
# ignored) is end_customer_exists, with both records in details so the screen can pick the one that is there.
module EndCustomers
  class Save < ApplicationService
    def initialize(end_customer:, main_contractor:, params:)
      @end_customer = end_customer
      @main_contractor = main_contractor
      @params = params
    end

    def call
      @end_customer.assign_attributes(@params)
      check_name!
      @end_customer.save!
      @end_customer
    rescue ActiveRecord::RecordNotUnique
      # Two saves of the same name at once (or a Managed Client's name): answer as for any duplicate.
      check_name!
      raise
    end

    private

    def check_name!
      return if @end_customer.name.blank?

      same = Client.kept.where(main_contractor_id: @main_contractor.id).where.not(id: @end_customer.id)
                   .find_by("lower(name) = lower(?)", @end_customer.name)
      return unless same

      nothing = @end_customer.new_record? ? "Nothing was added" : "The name was not changed"
      raise Error.new("#{same.name} is already one of #{@main_contractor.name}'s End Customers. #{nothing}.",
                      code: "end_customer_exists", field: :name,
                      details: { end_customer: { id: same.id, name: same.name }, client: { id: @main_contractor.id, name: @main_contractor.name } })
    end
  end
end
