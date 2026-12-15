# Every minute: pending Bus Change Notices are sent by Convoy 1 hour before the first changed run (BusChangeNotices::SendDue).
class BusChangeNoticesJob < ApplicationJob
  queue_as :default

  def perform = BusChangeNotices::SendDue.call
end
