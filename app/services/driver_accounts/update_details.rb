# Convoy Admin > Sign-ups > Edit details: name and mobile (required), email (optional) and region (any, open or not).
# A new mobile must be free (no other account; no other live driver with it at the companies this person works for) and
# the companies' pending / active records follow it, as when the driver changes it in the app; it is unverified until the
# driver signs in with it. A new email is unverified too. Companies' profile copies are refreshed.
module DriverAccounts
  class UpdateDetails < ApplicationService
    def initialize(account:, params:)
      @account = account
      @params = params.to_h.symbolize_keys
    end

    def call
      name = @params.fetch(:name, @account.name).to_s.squish
      raise Error.new("Enter the driver's name", field_code: "required", field: :name, details: { name: [ "can't be empty" ] }) if name.blank?

      phone = @params.key?(:phone) ? DriverApp.phone!(@params[:phone]) : @account.phone
      region = @params.fetch(:country, @account.country)
      ActsAsTenant.without_tenant { save(name, phone, region) }
      @account
    rescue ActiveRecord::RecordNotUnique
      raise Error.new("That number or email is already used for another Driver account. Enter a different one", field_code: "exists", field: :phone, details: { phone: [ "is already used" ] })
    end

    private

    # The account and every company record of the person (any company).
    def save(name, phone, region)
      @account.transaction do
        phone_changed = phone != @account.phone
        DriverApp::ChangeMobile.check_free!(@account, phone) if phone_changed
        @account.assign_attributes(name:, country: region.presence && region.to_s.upcase)
        @account.assign_attributes(phone:, phone_verified_at: nil) if phone_changed
        @account.email = @params[:email] if @params.key?(:email)
        @account.email_verified_at = nil if @account.email_changed?
        @account.save!
        DriverApp::ChangeMobile.follow_companies(@account, phone) if phone_changed
        DriverApp::ShareProfile.call(account: @account) if phone_changed || @account.saved_change_to_email?
      end
    end
  end
end
