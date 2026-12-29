# A row of a revision that stands for a line (TripStop, TripRun): a new row that is no copy starts its own line, with its own
# id; the line goes when no revision has a row for it any more (and with it what hangs on it, as its foreign keys say).
module TripLineRow
  extend ActiveSupport::Concern

  included do
    before_create :start_line
    after_destroy :end_line
  end

  private

  def line_class = self.class.reflect_on_association(:line).klass

  def start_line
    return if line_id

    self.id ||= self.class.connection.select_value("SELECT nextval('#{self.class.sequence_name}')")
    line_class.insert({ id:, company_id:, trip_id: }, returning: false)
    self.line_id = id
  end

  def end_line
    line_class.where(id: line_id).delete_all unless self.class.unscoped.exists?(line_id:)
  end
end
