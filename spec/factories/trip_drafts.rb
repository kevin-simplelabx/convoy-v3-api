# == Schema Information
#
# Table name: trip_drafts
# Database name: primary
#
#  id             :uuid             not null, primary key
#  client_name    :string
#  first_saved_at :timestamptz      not null
#  first_stops    :string           default([]), not null, is an Array
#  form           :jsonb            not null
#  kind           :string
#  stops_count    :integer          default(0), not null
#  title          :string
#  trip_date      :date
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  company_id     :bigint           not null
#  user_id        :bigint           not null
#
# Indexes
#
#  index_trip_drafts_on_company_id            (company_id)
#  index_trip_drafts_on_owner_and_updated_at  (user_id,company_id,updated_at)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :trip_draft do
    company
    user
    form { { "kind" => "Ad Hoc / Charter", "title" => Faker::Lorem.words(number: 2).join(" "), "pts" => [ "Changi T3", "Sentosa" ] } }
    first_saved_at { Time.current }

    after(:build) { it.summarize! }
  end
end
