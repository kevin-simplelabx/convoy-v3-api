# A bell / inbox line (driver_notifications, app_notifications, child_notifications; V9-R6): `text_key` = which sentence of
# NotificationTexts, `params` = its data as it was then. The text is built when it is read or pushed, in the reader's Time
# Format, so a change of format shows on old lines too. Without a text_key, title / body are the words themselves (written
# by a person, or a line made before V9).
module RenderedText
  extend ActiveSupport::Concern

  included do
    validates :text_key, inclusion: { in: ->(_) { self::TEXTS.keys } }, allow_nil: true
    validates :title, presence: true, unless: :text_key
  end

  # [title, body]
  def text(time_format = TimeText.reader(company))
    return [ self[:title], self[:body] ] unless text_key

    self.class::TEXTS.render(text_key, params, time_format:, company: -> { company })
  end

  def title = text.first
  def body = text.last
end
