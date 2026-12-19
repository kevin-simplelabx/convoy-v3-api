# Fields shared by own drivers and operator drivers (Drivers and Operator Drivers pages).
class InvitedDriverBlueprint < ApplicationBlueprint
  fields :name, :preferred_name, :phone, :phone_display, :status, :invited_at, :responded_at, :joined_at, :left_at, :status_on
  # A pending invite lasts 48 hours (expires_at); after that it is declined by itself and shows as Expired.
  field(:expired) { |d| d.expired? }
  fields :expires_at, :expired_at
  field(:requested_by) { |d| d.requested_by&.shown_name }
  field(:photo) { |d| d.photo_info }
  field(:display) { |d| d.display_info }
  field(:kyc_shared) { |d| d.kyc_profile.present? }
  # Convoy suspended the driver's app account (Suspended by Convoy): no sign-in, no new trips.
  field(:account_suspended) { |d| d.account_suspended? }
  field(:last_vehicle) { |d| d.last_vehicle && { id: d.last_vehicle.id, plate: d.last_vehicle.plate } }
end
