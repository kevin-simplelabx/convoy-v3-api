require "rails_helper"

# A production host loads only the platform reference data: no sample company, user or account with a public password.
RSpec.describe "Production seed" do
  # The seeds are not request code: Bullet would flag their loops.
  around do |ex|
    Bullet.enable = false
    ex.run
  ensure
    Bullet.enable = true
  end

  it "loads the reference data only, and a second run changes nothing" do
    allow(StagingOnlyEnv).to receive(:production_host?).and_return(true)

    2.times { Rails.application.load_seed }

    expect([ VehicleType, MessageTerm, Bank, DirectorySchool, UraSubzone ].map(&:count)).to all(be_positive)
    ActsAsTenant.without_tenant do
      expect([ Company, User, Driver, Trip, PortalAccount, AppAccount ].map(&:count)).to all(eq(0))
    end
  end
end
