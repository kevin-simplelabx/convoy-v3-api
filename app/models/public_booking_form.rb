# == Schema Information
#
# Table name: public_booking_forms
# Database name: primary
#
#  id            :bigint           not null, primary key
#  enabled       :boolean          default(FALSE), not null
#  old_slugs     :string           default([]), not null, is an Array
#  set_at        :datetime
#  show_estimate :boolean          default(TRUE), not null
#  slug          :string(30)       not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  company_id    :bigint           not null
#  rate_card_id  :bigint
#  set_by_id     :bigint
#
# Indexes
#
#  index_public_booking_forms_on_company_id    (company_id) UNIQUE
#  index_public_booking_forms_on_old_slugs     (old_slugs) USING gin
#  index_public_booking_forms_on_rate_card_id  (rate_card_id)
#  index_public_booking_forms_on_set_by_id     (set_by_id)
#  index_public_booking_forms_on_slug          (slug) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (rate_card_id => rate_cards.id) ON DELETE => nullify
#  fk_rails_...  (set_by_id => users.id) ON DELETE => nullify
#

# The company's Public Booking Form (Plan & Dispatch > Client Requests > Public Booking Form, V7-E1): a page anyone can open
# at convoy.sg/<slug>/booking to ask for a trip. Says whether it is open, its short name (old ones keep redirecting), the
# rate card that prices it (nil = the default card), the vehicle types offered and whether the estimate shows.
# One per company, made on the first save (PublicBookingForms::Save). A slug in any form's slug or old_slugs is taken.
class PublicBookingForm < ApplicationRecord
  include TenantScoped
  audited

  SLUG_MAX = 30
  # Replaced short names kept (and still redirecting); older ones are freed for any company.
  OLD_SLUGS_KEPT = 10
  # Words left out of a short name made from a company name ("Harbour Coaches Pte Ltd" -> "harbourcoaches").
  LEGAL_WORDS = /\b(pte|ltd|private|limited|llp|sdn|bhd|co|company)\b\.?/

  belongs_to :rate_card, optional: true
  belongs_to :set_by, class_name: "User", optional: true
  has_many :offered_types, class_name: "PublicBookingFormVehicleType", dependent: :destroy, inverse_of: :public_booking_form
  has_many :vehicle_types, through: :offered_types

  validates :slug, presence: true, format: { with: /\A[a-z0-9]{1,30}\z/, allow_blank: true }
  validates :enabled, :show_estimate, inclusion: { in: [ true, false ] }

  # The prototype's rule (pubbk.js uidSlug): lower case letters and numbers only, at most 30.
  def self.slugify(text) = text.to_s.downcase.gsub(LEGAL_WORDS, "").gsub(/[^a-z0-9]+/, "").first(SLUG_MAX)

  # Whether another company uses the short name, now or before.
  def self.slug_taken?(slug, company_id:)
    ActsAsTenant.without_tenant do
      where.not(company_id:).where("slug = :slug OR old_slugs @> ARRAY[:slug]::varchar[]", slug:).exists?
    end
  end

  # The short name a company starts with: from its name, numbered when another company has it.
  def self.suggest_slug(company)
    base = slugify(company.short_name.presence || company.name).presence || slugify(company.code).presence || "booking"
    slug = base
    n = 1
    slug = "#{base.first(SLUG_MAX - 3)}#{n += 1}" while slug_taken?(slug, company_id: company.id)
    slug
  end

  # The public page of a short name (V7-E2), outside any company: [form, nil] for a current one, [form, true] for an
  # old one (the page sends the visitor to form.slug), nil when no form has or had it.
  def self.for_slug(slug)
    slug = slug.to_s.downcase
    return unless slug.match?(/\A[a-z0-9]{1,30}\z/)

    ActsAsTenant.without_tenant do
      form = includes(:company).find_by(slug:)
      next [ form, nil ] if form

      old = includes(:company).find_by("old_slugs @> ARRAY[?]::varchar[]", slug)
      [ old, true ] if old
    end
  end

  # The form of the current company (unsaved, with its defaults, until the first save).
  def self.current
    company = ActsAsTenant.current_tenant or raise ActsAsTenant::Errors::NoTenantSet # Convoy Admin, no company picked
    find_by(company_id: company.id) || new(company:, slug: suggest_slug(company))
  end

  # The card that prices the form: the picked one while it is active, else the default card.
  def card
    return rate_card if rate_card && !rate_card.archived?

    RateCard.for_client(nil)
  end
end
