# Gets a new OneMap token every day, so the token in use always has days left and no request waits for it.
class OneMapTokenRefreshJob < ApplicationJob
  queue_as :default

  retry_on Geo::OneMap::Unavailable, wait: 10.minutes, attempts: 5

  def perform = Geo::OneMapToken.refresh!
end
