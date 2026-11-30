# == Schema Information
#
# Table name: school_bus_bay_photos
# Database name: primary
#
#  id                :bigint           not null, primary key
#  photo             :string           not null
#  position          :integer          default(0), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  company_id        :bigint           not null
#  school_bus_bay_id :bigint           not null
#
# Indexes
#
#  index_school_bus_bay_photos_on_school_bus_bay_id  (school_bus_bay_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (school_bus_bay_id => school_bus_bays.id) ON DELETE => cascade
#
# A photo of a School Bus Bay "from where the children wait" (up to 3 per bay, resized to 1200 px wide; private file, read
# through a signed download link).
class SchoolBusBayPhoto < ApplicationRecord
  include TenantScoped
  audited associated_with: :bus_bay

  mount_uploader :photo, BusBayPhotoUploader

  belongs_to :bus_bay, class_name: "SchoolBusBay", foreign_key: :school_bus_bay_id, inverse_of: :photos

  validates :photo, presence: true
end
