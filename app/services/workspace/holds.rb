# Trips someone is dragging (WorkspaceChannel hold / release): Redis key hold:<company>:<scope>:<key> = user id, TTL 10 s,
# refreshed by the holder every few seconds, so a closed tab frees the trip by itself. Specs use an in-memory store.
# A Redis outage never blocks a write: the check says "not held" (reported).
module Workspace
  module Holds
    TTL = 10

    TAKE = <<~LUA.freeze
      local v = redis.call('GET', KEYS[1])
      if not v then redis.call('SET', KEYS[1], ARGV[1], 'EX', ARGV[2]) return ARGV[1] end
      if v == ARGV[1] then redis.call('EXPIRE', KEYS[1], ARGV[2]) end
      return v
    LUA
    DROP = "if redis.call('GET', KEYS[1]) == ARGV[1] then return redis.call('DEL', KEYS[1]) end return 0".freeze

    module_function

    # Takes (or refreshes) the hold; returns the user id that holds it: the caller's when it worked, else the other user's.
    def take(company_id, scope, key, user_id)
      holder = backend.take(name(company_id, scope, key), user_id.to_s)
      holder.to_i
    rescue Redis::BaseError => e
      report(e)
      user_id
    end

    def release(company_id, scope, key, user_id)
      backend.drop(name(company_id, scope, key), user_id.to_s)
    rescue Redis::BaseError => e
      report(e)
    end

    # The user id holding it, or nil.
    def holder(company_id, scope, key)
      backend.get(name(company_id, scope, key))&.to_i
    rescue Redis::BaseError => e
      report(e)
      nil
    end

    def name(company_id, scope, key) = "convoy_v3:hold:#{company_id}:#{scope}:#{key}"

    def backend = @backend ||= Rails.env.test? ? Memory.new : Store.new

    def report(error)
      raise error if Rails.env.test?

      Rails.error.report(error, handled: true, context: { workspace: true })
    end

    class Store
      def take(name, uid) = redis.eval(TAKE, keys: [ name ], argv: [ uid, TTL ])
      def drop(name, uid) = redis.eval(DROP, keys: [ name ], argv: [ uid ])
      def get(name) = redis.get(name)

      private

      def redis = @redis ||= Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/1"))
    end

    class Memory
      def initialize
        @rows = {}
        @lock = Mutex.new
      end

      def take(name, uid)
        @lock.synchronize do
          held = live(name)
          @rows[name] = { uid:, until: TTL.seconds.from_now } if held.nil? || held[:uid] == uid
          @rows[name][:uid]
        end
      end

      def drop(name, uid) = @lock.synchronize { @rows.delete(name) if live(name)&.dig(:uid) == uid }
      def get(name) = @lock.synchronize { live(name)&.dig(:uid) }
      def clear = @lock.synchronize { @rows.clear }

      private

      def live(name)
        row = @rows[name]
        row if row && row[:until].future?
      end
    end
  end
end
