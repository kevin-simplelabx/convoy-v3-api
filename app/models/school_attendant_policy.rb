# Bus Attendants: which buses of a school need one — sizes the law requires (statutory), all sizes, or chosen sizes (the
# law's always included) — and who usually provides them (the operator or us). Prices come from Operator Pay.
# Hand Over to an Adult (V7-K1): riders of these levels are never left alone at a stop (level names of the school).
# == Schema Information
#
# Table name: school_attendant_policies
# Database name: primary
#
#  id              :bigint           not null, primary key
#  handover_adult  :boolean          default(FALSE), not null
#  handover_levels :string           default([]), not null, is an Array
#  needs           :string           default("statutory"), not null
#  provided_by     :string           default("operator"), not null
#  sizes           :string           default([]), not null, is an Array
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint           not null
#  school_id       :bigint           not null
#
# Indexes
#
#  index_school_attendant_policies_on_school_id  (school_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (school_id => schools.id)
#
class SchoolAttendantPolicy < ApplicationRecord
  include TenantScoped
  audited associated_with: :school

  NEEDS = %w[statutory all selected].freeze
  PROVIDERS = %w[operator us].freeze

  belongs_to :school

  validates :needs, inclusion: { in: NEEDS }
  validates :provided_by, inclusion: { in: PROVIDERS }
  validate { errors.add(:base, "Pick at least one bus size") if needs == "selected" && sizes.empty? }
  validate { errors.add(:sizes, "That bus size is not known. Pick sizes from the list") unless (sizes - SchoolBus::BUS_TYPES.keys).empty? }
  validate { errors.add(:base, "Pick the levels handed over to an adult") if handover_adult && handover_levels.empty? }

  # The sizes the law requires are always ticked; an empty pick stays empty so validation can reject it.
  before_validation { self.sizes = (sizes | SchoolBus.statutory_sizes).sort if needs == "selected" && sizes.any? }

  # Levels kept to the school's own (in its order), duplicates and blanks dropped.
  def handover_levels=(list)
    names = Array(list).map { it.to_s.strip }.compact_blank
    known = school&.levels&.map(&:name)
    super(known ? known.select { names.include?(it) } : names.uniq)
  end

  # Bus sizes that need an attendant.
  def needed_sizes
    case needs
    when "all" then SchoolBus::BUS_TYPES.keys
    when "selected" then sizes
    else SchoolBus.statutory_sizes
    end
  end
end
