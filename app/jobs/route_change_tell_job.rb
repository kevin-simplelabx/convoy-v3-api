# Every minute: route changes whose time to tell has come, and the reminder at 5 PM the day before (RouteChanges::SendDue).
class RouteChangeTellJob < ApplicationJob
  queue_as :default

  def perform = RouteChanges::SendDue.call
end
