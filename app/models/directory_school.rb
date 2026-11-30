# == Schema Information
#
# Table name: directory_schools
# Database name: primary
#
#  id            :bigint           not null, primary key
#  discarded_at  :datetime
#  name          :string           not null
#  name_key      :string           not null
#  other_names   :string           default([]), not null, is an Array
#  search_text   :text             not null
#  source        :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  created_by_id :bigint
#
# Indexes
#
#  index_directory_schools_kept_on_name      (name) WHERE (discarded_at IS NULL)
#  index_directory_schools_on_created_by_id  (created_by_id)
#  index_directory_schools_on_name_key       (name_key) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#
# Convoy's school directory (C6): every school a parent can pick for a child in the Convoy App, whichever company (if any)
# runs its buses. Platform data (not TenantScoped), no country. Rows come from the seed (the HTML list), from the schools
# transport companies add in Convoy OS (School#list_in_directory), and from Schools to Check (Added as New). A discarded row
# no longer shows in the search (a Schools to Check "Added as New" taken back); children already on it keep it.
class DirectorySchool < ApplicationRecord
  include Discard::Model
  audited

  SOURCES = %w[seed company school_check admin].freeze
  WORD_SPLIT = /[\s()\-]+/

  belongs_to :created_by, class_name: "User", optional: true
  has_many :dependants, dependent: :nullify

  normalizes :name, with: ->(v) { v.to_s.squish }
  normalizes :other_names, with: ->(v) { Array(v).map { it.to_s.squish }.compact_blank.uniq }

  before_validation :set_keys

  validates :name, presence: true, length: { maximum: 120 }
  validates :name_key, uniqueness: { message: "is already on the school list" }
  validates :source, inclusion: { in: SOURCES }

  after_create_commit { SchoolChecks::Listed.call(self) unless source == "school_check" }

  # The tidied name used to group typed names and find listed schools: lower case, no dots / apostrophes, single spaces,
  # a final " school" dropped ("St. Stephen's School" → "st stephens").
  def self.key_of(name)
    name.to_s.downcase.delete(".'’").squish.delete_suffix(" school")
  end

  # Words for the word-start search: lower case, dots / apostrophes dropped, split on spaces, brackets and hyphens.
  def self.words_of(text) = text.to_s.downcase.delete(".'’").split(WORD_SPLIT).compact_blank

  # Every typed word must start a word of the name (or of another name): "bedok gr" finds Bedok Green Primary School.
  def self.matching(query)
    words_of(query).reduce(kept) { |scope, word| scope.where("search_text LIKE ?", "% #{sanitize_sql_like(word)}%") }
  end

  # The listed school with this name (tidied), or one of its other names.
  def self.listed(name)
    key = key_of(name)
    return if key.blank?

    kept.find_by(name_key: key) || kept.find_by("EXISTS (SELECT 1 FROM unnest(other_names) o WHERE LOWER(o) = ?)", name.to_s.squish.downcase)
  end

  # The row for a company's school name: the existing one (brought back if a check had taken it away), or a new one.
  def self.ensure!(name, source:, created_by: nil)
    row = find_by(name_key: key_of(name))
    return row.tap { it.undiscard if it.discarded? } if row

    create!(name:, source:, created_by:)
  rescue ActiveRecord::RecordNotUnique
    find_by!(name_key: key_of(name))
  end

  private

  def set_keys
    self.name_key = self.class.key_of(name)
    self.search_text = " #{([ name ] + other_names).flat_map { self.class.words_of(it) }.uniq.join(' ')} "
  end
end
