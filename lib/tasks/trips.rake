namespace :trips do
  desc "List runs a one-off trip left on an old date when it was moved (changes nothing)"
  task left_behind_runs: :environment do
    Company.find_each do |company|
      ActsAsTenant.with_tenant(company) do
        rows = Trips::LeftBehindRuns.call
        puts "#{company.code}: #{rows.empty? ? 'none' : "#{rows.size} runs"}"
        rows.each { puts "  #{it}" }
      end
    end
  end
end
