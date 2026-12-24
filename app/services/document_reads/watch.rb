# V8-E2: ticked by Ai::Extract about once a second while Claude streams the answer to a DocumentRead.
# - Stops the read when it passed its 150 s limit (:timeout) or is no longer pending (:cancelled: Stop, or the sweeper).
# - Writes `progress` { stage: "reading" | "answering", found: {...} } from the complete part of the answer so far
#   (the reader's #progress), only when it changed.
module DocumentReads
  class Watch
    attr_writer :reader

    def initialize(read)
      @read = read
      @last = nil
    end

    def tick(text)
      return :timeout if Time.current >= @read.deadline
      return :cancelled unless DocumentRead.where(id: @read.id).pick(:status) == "pending"

      progress = { "stage" => text.present? ? "answering" : "reading", "found" => found(text) }
      @read.update_columns(progress:, updated_at: Time.current) if progress != @last
      @last = progress
      nil
    end

    private

    # Progress must never break a read: an odd half answer shows nothing new.
    def found(text)
      return {} if @reader.nil? || text.blank?

      @reader.progress(Ai::PartialJson.parse(text)).deep_stringify_keys
    rescue StandardError => e
      Rails.logger.warn("[document_reads] progress: #{e.class}: #{e.message}")
      {}
    end
  end
end
