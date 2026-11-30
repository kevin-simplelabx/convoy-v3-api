# A school joined the directory another way (a transport company added it in Convoy OS, the seed, Convoy Admin) while
# parents' typed name for it still waits in Schools to Check: the row closes as Added as New School and its children move
# onto the listed school, so the page never asks about a name that is already on the list.
module SchoolChecks
  class Listed < ApplicationService
    NOTE = "Already on the school list".freeze

    def initialize(row)
      @row = row
    end

    def call
      check = SchoolCheck.to_check.find_by(key: @row.name_key) or return
      check.update!(status: "added", directory_school: @row, note: check.note || NOTE, decided_by: nil, decided_at: Time.current)
      SchoolChecks.move_children(check, @row)
    end
  end
end
