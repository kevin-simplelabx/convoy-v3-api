# Don't Send on a pending notice: kept as not_sent with who decided, so the list shows what was decided.
module BusChangeNotices
  class Drop < ApplicationService
    def initialize(notice:, user:, now: Time.current)
      @notice = notice
      @user = user
      @now = now
    end

    def call
      @notice.with_lock do
        raise Error.new("This notice is no longer pending", code: "not_pending") unless @notice.pending?

        @notice.update!(status: "not_sent", send_at: nil, decided_by: @user, decided_at: @now)
      end
      @notice
    end
  end
end
