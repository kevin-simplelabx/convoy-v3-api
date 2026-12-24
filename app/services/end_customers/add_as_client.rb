# V7-R2 Add as Client: an End Customer of a main contractor becomes a Managed Client (so it can be billed, V7-G1).
# - No Managed Client has its name: the row itself turns managed (it stays on the main contractor's list).
# - A Managed Client of that name exists and has no main contractor: merge. Its trips, bookings, contacts and sites
#   tagged with the End Customer move to that client, which joins the main contractor's list; the End Customer row goes.
# - That Managed Client is already another main contractor's End Customer: refused (one row has one main contractor).
module EndCustomers
  class AddAsClient < ApplicationService
    # V7-R1: a trip's End Customer is its party row (moved below).
    TAGGED = [ Booking, ClientContact, ClientSite ].freeze

    def initialize(end_customer:)
      @end_customer = end_customer
    end

    def call
      raise Error, "#{@end_customer.name} is already a Managed Client. Reload the list" if @end_customer.managed?

      Client.transaction do
        @end_customer.lock!
        same = Client.kept.managed.where.not(kind: "individual").where.not(id: @end_customer.id)
                     .find_by("lower(name) = ?", @end_customer.name.downcase)
        same ? merge_into(same) : @end_customer.tap { it.update!(managed: true) }
      end
    end

    private

    def merge_into(client)
      if client.main_contractor_id
        raise Error.new("#{client.name} is already a Managed Client as an End Customer of #{client.main_contractor.name}. Rename one of them first", code: "end_customer_elsewhere")
      end

      main = @end_customer.main_contractor
      # Plain column moves (no callbacks): the rows only change which client row their End Customer tag points to.
      TAGGED.each { it.where(client_end_customer_id: @end_customer.id).update_all(client_end_customer_id: client.id) } # rubocop:disable Rails/SkipsModelValidations
      TripParty.where(client_id: @end_customer.id).update_all(client_id: client.id) # rubocop:disable Rails/SkipsModelValidations
      @end_customer.reload.destroy!
      client.update!(main_contractor: main)
      client
    end
  end
end
