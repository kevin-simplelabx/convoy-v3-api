# == Schema Information
#
# Table name: document_reads
# Database name: primary
#
#  id            :bigint           not null, primary key
#  cancelled_at  :datetime
#  context       :string
#  error         :text
#  file          :string
#  finished_at   :datetime
#  input_text    :text
#  input_tokens  :integer
#  kind          :string           not null
#  model         :string
#  output_tokens :integer
#  prefer        :string
#  progress      :jsonb
#  result        :jsonb
#  started_at    :datetime
#  status        :string           default("pending"), not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  company_id    :bigint           not null
#  user_id       :bigint
#
# Indexes
#
#  index_document_reads_on_company_id                          (company_id)
#  index_document_reads_on_company_id_and_kind_and_created_at  (company_id,kind,created_at)
#  index_document_reads_on_user_id                             (user_id)
#  index_document_reads_pending                                (created_at) WHERE ((status)::text = 'pending'::text)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (user_id => users.id)
#
# A file or pasted text read by Claude in the background (DocumentReadJob). The front end polls it, fills its form
# from `result`, then saves the form with document_read_id so the same file is attached without uploading it again.
# V8-E2: while it reads, `progress` shows what the streamed answer has found so far; the user who started it may Stop it
# (`cancelled`: the stream is closed, no result is ever written); it fails "took too long" after LIMIT.
class DocumentRead < ApplicationRecord
  acts_as_tenant :company

  READERS = {
    "log_card" => "Ai::Readers::LogCard",
    "insurance" => "Ai::Readers::Insurance",
    "trip_message" => "Ai::Readers::TripMessage",
    "trip_fill" => "Ai::Readers::TripFill",
    "maintenance_invoice" => "Ai::Readers::MaintenanceInvoice",
    "route_list" => "Ai::Readers::RouteList",
    "fuel_receipt" => "Ai::Readers::FuelReceipt",
    "vehicle_loan_schedule" => "Ai::Readers::VehicleLoanSchedule",
    "rental_agreement" => "Ai::Readers::RentalAgreement",
    "school_calendar" => "Ai::Readers::SchoolCalendar"
  }.freeze

  # Limits on Claude spend (each read is one paid call; see also Ai::Extract::MAX_INPUT_TOKENS and the per-user limits in
  # rack_attack.rb): pasted text up to 20,000 characters, and AI_READS_PER_COMPANY_DAY reads (default 200) per company
  # per day in its timezone, failed reads included.
  MAX_TEXT = 20_000
  DAILY_LIMIT = ENV.fetch("AI_READS_PER_COMPANY_DAY", 200).to_i
  # V8-E2: a read gives up this long after it was asked for (queue time included); the sweeper fails a pending read a
  # little later (GRACE), for a job that died.
  LIMIT = 150.seconds
  GRACE = 30.seconds
  TOO_LONG = "It took too long. Try again, or fill in the details yourself"

  mount_uploader :file, DocumentUploader

  belongs_to :user, optional: true

  enum :status, { pending: "pending", done: "done", failed: "failed", cancelled: "cancelled" }, validate: true

  scope :stuck, -> { pending.where(created_at: ...(LIMIT + GRACE).ago) }

  validates :kind, inclusion: { in: READERS.keys }
  validates :prefer, inclusion: { in: Ai::Readers::TripFill::PREFERS }, allow_nil: true
  validates :context, inclusion: { in: Ai::Readers::TripFill::CONTEXTS }, allow_nil: true
  validate :file_or_text
  validate :readable_file
  validates :input_text, length: { maximum: MAX_TEXT, message: "is too long to read (%{count} characters at most)" }
  validate :within_daily_limit, on: :create

  after_create_commit { DocumentReadJob.perform_later(company_id, id) }

  # The browser's file name, kept to explain a file that cannot be read (CarrierWave drops a type it does not take).
  def file=(value)
    @sent_name = value.respond_to?(:original_filename) ? value.original_filename : nil
    @sent_type = value.respond_to?(:content_type) ? value.content_type : nil
    super
  end

  def reader = READERS.fetch(kind).constantize

  # Run the read (called by the job). A reader error leaves the read failed with a message for the user. The result is
  # only written while the read is still pending, in one UPDATE, so a Stop or the sweeper always wins.
  def perform!
    return finish!(status: "failed", error: TOO_LONG) if Time.current >= deadline

    update_columns(started_at: Time.current, progress: { stage: "reading" })
    data, reply = reader.read(attachment: file.presence, text: input_text, options: { prefer:, context: }, watch: DocumentReads::Watch.new(self))
    finish!(status: "done", result: data, model: reply.model, input_tokens: reply.input_tokens, output_tokens: reply.output_tokens,
            error: nil, progress: (progress || {}).merge("stage" => "done"))
  rescue Ai::Extract::Stopped => e
    finish!(status: "failed", error: TOO_LONG) if e.reason == :timeout
  rescue ApplicationService::Error => e
    finish!(status: "failed", error: e.message)
  end

  # Stop (only the user who started it; the policy checks). A read that already ended is left as it is.
  def cancel!
    DocumentRead.where(id:, status: "pending").update_all(status: "cancelled", cancelled_at: Time.current, finished_at: Time.current,
                                                         updated_at: Time.current)
    reload
  end

  # The poll fails a read whose job never answered (also done by DocumentReadsSweepJob every minute).
  def expire_if_stuck!
    return self unless pending? && created_at < (LIMIT + GRACE).ago

    finish!(status: "failed", error: TOO_LONG)
    reload
  end

  def deadline = created_at + LIMIT

  # Result keys as symbols ({} until done).
  def data = (done? && result || {}).deep_symbolize_keys

  # The route list in this read: a route_list read, or a trip_fill read that turned out to be one (nil otherwise).
  def route_list_data
    return data.presence if kind == "route_list"

    data[:route_list] if kind == "trip_fill" && data[:kind] == "route_list"
  end

  # V8-E1: the name a route list is kept under (Earlier Lists): the file name, or "Pasted list 25/12/2026".
  def source_name
    file.file&.filename.presence || (input_text.present? ? "Pasted list #{created_at.in_time_zone(company.timezone).strftime('%d/%m/%Y')}" : nil)
  end

  # A copy of the read file to mount on another record.
  def file_copy
    raise ApplicationService::Error, "This read has no file" if file.blank?

    file.local_file
  end

  private

  # One UPDATE that only lands while the read is pending.
  def finish!(**attrs)
    DocumentRead.where(id:, status: "pending").update_all(attrs.merge(finished_at: Time.current, updated_at: Time.current))
  end

  def file_or_text
    errors.add(:base, "Add a file or a message") if file.blank? && input_text.blank? && @sent_name.blank?
  end

  # V8-E1: an old .xls or a type Claude cannot read answers 422 with what to do, before any paid call.
  def readable_file
    return if @sent_name.blank?

    code, message = Ai::Attachment.problem(@sent_name, @sent_type)
    return unless code

    errors.delete(:file)
    errors.add(:file, code, message:)
  end

  def within_daily_limit
    today = Time.current.in_time_zone(company.timezone).all_day
    return if DocumentRead.where(company_id:, created_at: today).count < DAILY_LIMIT

    errors.add(:base, "Your company has used today's #{DAILY_LIMIT} reads with Claude. Try again tomorrow")
  end
end
