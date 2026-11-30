# R12: the Driver app offers Citizen / Permanent Resident / Work Pass / Other (was Singapore Citizen, Employment Pass,
# S Pass, Work Permit). Moves the stored values of the driver's account and each company's copy.
class ChangeResidentialStatusValues < ActiveRecord::Migration[8.1]
  MAP = { "Singapore Citizen" => "Citizen", "Employment Pass" => "Work Pass", "S Pass" => "Work Pass", "Work Permit" => "Work Pass" }.freeze

  def up
    safety_assured do
      %w[driver_accounts driver_kyc_profiles].each do |table|
        MAP.each { |from, to| execute "UPDATE #{table} SET residential_status = '#{to}' WHERE residential_status = '#{from}'" }
      end
    end
  end

  def down; end
end
