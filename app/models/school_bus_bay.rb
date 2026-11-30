# == Schema Information
#
# Table name: school_bus_bays
# Database name: primary
#
#  id              :bigint           not null, primary key
#  name            :string
#  street_view_url :string
#  where_to_wait   :text
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint           not null
#  school_id       :bigint           not null
#  updated_by_id   :bigint
#
# Indexes
#
#  index_school_bus_bays_on_school_id      (school_id) UNIQUE
#  index_school_bus_bays_on_updated_by_id  (updated_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (school_id => schools.id) ON DELETE => cascade
#  fk_rails_...  (updated_by_id => users.id) ON DELETE => nullify
#
# School Bus › Schools › a school › Bus Bay (C5): where the bus waits at the school, for the Convoy App child's My Stops
# ("At school"). One per school, no pin (as the HTML); every field optional. Saved on every change (autosave) with
# updated_by / at. Not a library stop: nothing in routing reads it yet.
class SchoolBusBay < ApplicationRecord
  include TenantScoped
  audited associated_with: :school

  MAX_PHOTOS = 3

  belongs_to :school, inverse_of: :bus_bay
  belongs_to :updated_by, class_name: "User", optional: true
  has_many :photos, -> { order(:position, :id) }, class_name: "SchoolBusBayPhoto", dependent: :destroy, inverse_of: :bus_bay

  normalizes :name, :street_view_url, with: ->(v) { v.to_s.squish.presence }
  normalizes :where_to_wait, with: ->(v) { v.to_s.strip.presence }

  validates :name, length: { maximum: 120 }
  validates :where_to_wait, length: { maximum: 1000 }
  validates :street_view_url, length: { maximum: 2000 }, format: { with: %r{\Ahttps?://\S+\z}i, message: "must be a web link (https://…)" }, allow_nil: true

  # The name shown when none is saved: "[School] bus bay".
  def self.placeholder(school) = "#{school.name} bus bay"

  def set? = name.present? || where_to_wait.present? || photos.any?
end
