# V9-R2: trips in dated revisions (.notes/domains/trips.md § Revisions).
namespace :trip_revisions do
  desc "Check that every trip and run has its revision (changes nothing)"
  task check: :environment do
    Company.find_each do |c|
      ActsAsTenant.with_tenant(c) do
        Time.use_zone(c.timezone) do
          problems = TripRevisions::Check.call
          puts "#{c.code}: #{problems.empty? ? 'all well' : ''}"
          problems.each { puts "  #{it}" }
        end
      end
    end
  end
end
