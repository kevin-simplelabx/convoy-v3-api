# == Schema Information
#
# Table name: school_checks
# Database name: primary
#
#  id                  :bigint           not null, primary key
#  asks_count          :integer          default(0), not null
#  decided_at          :datetime
#  key                 :string           not null
#  last_asked_at       :datetime
#  name                :string           not null
#  note                :text
#  status              :string           default("to_check"), not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  decided_by_id       :bigint
#  directory_school_id :bigint
#
# Indexes
#
#  index_school_checks_on_decided_by_id                            (decided_by_id)
#  index_school_checks_on_directory_school_id                      (directory_school_id)
#  index_school_checks_on_key                                      (key) UNIQUE
#  index_school_checks_on_status_and_asks_count_and_last_asked_at  (status,asks_count DESC,last_asked_at DESC)
#
# Foreign Keys
#
#  fk_rails_...  (decided_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (directory_school_id => directory_schools.id) ON DELETE => nullify
#
# Convoy Admin › Schools to Check (C7): one row per tidied school name parents typed that is not in the directory
# (DirectorySchool.key_of), with every ask under it. Convoy Admin decides: Added as New School (a directory row, everyone
# finds it), Same as a Listed School (the children who carry the name move to that school at once), Not a School (status
# only; the name stays with the child). Platform data. Writers: SchoolChecks::Ask, ::Decide, ::Listed.
class SchoolCheck < ApplicationRecord
  audited

  STATUS_LABELS = { "to_check" => "To Check", "added" => "Added as New School", "same" => "Same as a Listed School",
                    "not_school" => "Not a School" }.freeze
  NOT_LISTED_NOTE = "This school is not on our list yet. We will check the name and add it. You can still add your child; " \
                    "bus service shows once a bus company runs it on Convoy.".freeze

  belongs_to :directory_school, optional: true
  belongs_to :decided_by, class_name: "User", optional: true
  has_many :asks, -> { order(created_at: :desc, id: :desc) }, class_name: "SchoolCheckAsk", inverse_of: :school_check, dependent: :delete_all
  has_many :dependants, dependent: :nullify

  enum :status, { to_check: "to_check", added: "added", same: "same", not_school: "not_school" }, validate: true

  normalizes :note, with: ->(v) { v.to_s.strip.presence }

  validates :key, :name, presence: true
  validates :key, uniqueness: true
  validates :note, length: { maximum: 1000 }

  scope :done, -> { where.not(status: :to_check) }
  scope :admin_order, -> { order(asks_count: :desc, last_asked_at: :desc, id: :desc) }

  # What the child form says under a school that carries this name ("Convoy checked this name: it is …" once it is matched).
  def note_for_parent
    if same? && directory_school then "Convoy checked this name: it is #{directory_school.name}."
    elsif to_check? || not_school? then NOT_LISTED_NOTE
    end
  end
end
