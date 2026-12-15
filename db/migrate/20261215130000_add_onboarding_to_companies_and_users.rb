# V4-A5: new company onboarding. started_empty = the company was created by Convoy Admin (it gets the Get Started
# checklist by itself; existing companies stay false); tour_done_at = someone finished or skipped the menu tour;
# users.get_started_hidden_at = this user hid the checklist.
class AddOnboardingToCompaniesAndUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :companies, :started_empty, :boolean, default: false, null: false
    add_column :companies, :tour_done_at, :datetime
    add_column :users, :get_started_hidden_at, :datetime
  end
end
