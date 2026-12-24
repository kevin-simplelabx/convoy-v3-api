class DocumentReadBlueprint < ApplicationBlueprint
  fields :kind, :status, :error, :prefer, :created_at, :started_at, :finished_at, :cancelled_at
  # `context` is also Draper's own method: read the column from the record.
  field(:context) { |r| (r.is_a?(Draper::Decorator) ? r.object : r).context }
  field(:result) { |r| r.done? ? r.result : nil }
  # V8-E2: { stage: "reading" | "answering" | "done", found: {...} } while Claude reads (null before the job starts).
  field(:progress) { |r| r.cancelled? ? nil : r.progress }
  # V8-E1: the name a route list is kept under (file name, or "Pasted list 25/12/2026").
  field(:source_name) { |r| r.source_name }
  field(:file) { |r| r.file_info(:file) }
end
