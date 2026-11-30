# Staff Access domains of a Managed Client: read by any company user, changed by any company user who may edit the client
# (Convoy Admin: view only here; approves them in Staff Access Requests, StaffAccessRequestsController).
class ClientEmailDomainPolicy < ApplicationPolicy
  def resend? = write?
end
