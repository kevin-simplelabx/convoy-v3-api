# Declines the connection requests (driver invitations) not answered within 48 hours.
class ConnectionRequestsExpireJob < ApplicationJob
  queue_as :default

  def perform = DriverApp::ConnectionRequests.expire_due!
end
