# Per-request values the models need without a controller: the signed-in Convoy OS user (Download puts it in the link of
# a sensitive file, so opening it can be logged), and the reader's own Time Format in the Driver app and the Convoy App
# (TimeText; nil = the company's).
class Current < ActiveSupport::CurrentAttributes
  attribute :user, :time_format
end
