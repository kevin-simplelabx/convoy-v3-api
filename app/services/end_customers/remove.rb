# V7-R2 Remove an End Customer from a main contractor's list: deleted when nothing uses it (its contacts go, its sites
# lose the tag), discarded when trips or bookings use it (they keep showing the name). A Managed Client is not removed here.
module EndCustomers
  class Remove < ApplicationService
    def initialize(end_customer:)
      @end_customer = end_customer
    end

    def call
      raise Error.new("#{@end_customer.name} is a Managed Client. Delete it in Managed Clients instead", code: "managed") if @end_customer.managed?

      @end_customer.end_customer_in_use? ? @end_customer.discard! : @end_customer.destroy!
    end
  end
end
