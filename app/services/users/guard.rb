# Who may act on whom in Settings > Users: only a Super Admin acts on a Super Admin or makes one, nobody suspends
# or deletes themselves, and the company always keeps at least one active Super Admin.
module Users
  module Guard
    private

    def guard_owner!(target)
      raise ApplicationService::Error.new("#{target.name} is a Super Admin, and only a Super Admin can change a Super Admin. Ask a Super Admin to do it", code: "owner_only") if target.owner? && !@actor.owner?
    end

    def guard_self!(target, verb)
      raise ApplicationService::Error.new("You can't #{verb} yourself. Ask another admin to do it", code: "self_action") if target.id == @actor.id
    end

    # Call after the change, inside the transaction.
    def keep_an_owner!(company)
      return if company.users.kept.active.where(owner: true).exists?

      raise ApplicationService::Error.new("This would leave no active Super Admin. Make someone else a Super Admin first", code: "last_owner")
    end
  end
end
