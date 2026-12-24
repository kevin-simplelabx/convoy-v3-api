# Per-request values the models need without a controller: the signed-in Convoy OS user (Download puts it in the link of
# a sensitive file, so opening it can be logged).
class Current < ActiveSupport::CurrentAttributes
  attribute :user
end
