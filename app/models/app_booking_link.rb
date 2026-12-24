# A booking added to a Convoy App account by its Booking ID (V8-B3, ConvoyApp::Bookings::AddByCode). It shows in the
# person's Personal account of the booking's company; adding it does not close the booking's web link.
# == Schema Information
#
# Table name: app_booking_links
# Database name: primary
#
#  id             :bigint           not null, primary key
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  app_account_id :bigint           not null
#  booking_id     :bigint           not null
#  company_id     :bigint           not null
#
# Indexes
#
#  index_app_booking_links_on_app_account_id_and_booking_id  (app_account_id,booking_id) UNIQUE
#  index_app_booking_links_on_booking_id                     (booking_id)
#  index_app_booking_links_on_company_id_and_app_account_id  (company_id,app_account_id)
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => cascade
#  fk_rails_...  (booking_id => bookings.id) ON DELETE => cascade
#  fk_rails_...  (company_id => companies.id)
#
class AppBookingLink < ApplicationRecord
  include TenantScoped
  audited associated_with: :booking

  belongs_to :app_account
  belongs_to :booking

  validates :booking_id, uniqueness: { scope: :app_account_id }
end
