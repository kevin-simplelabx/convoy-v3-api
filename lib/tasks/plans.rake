namespace :plans do
  desc "List School Bus plans split on a date that lost a cover bus, a Route Charge or a change made by hand on a run (COMPANY=code to limit). Reads only"
  task split_losses: :environment do
    scope = ENV["COMPANY"] ? Company.where(code: ENV["COMPANY"]) : Company.all
    total = 0
    ActiveRecord::Base.transaction do
      ActiveRecord::Base.connection.execute("SET TRANSACTION READ ONLY")
      scope.order(:id).each do |company|
        list = ActsAsTenant.with_tenant(company) { Time.use_zone(company.timezone) { Plans::SplitLosses.call } }
        total += list.size
        list.each do |l|
          dates = l.from == l.to ? l.from.to_s : "#{l.from} to #{l.to || 'open'}"
          puts [ company.code, l.school, l.route, dates, l.kind, l.what, ("#{l.days} school days" if l.days.to_i > 1), l.amount ? "S$#{format('%.2f', l.amount)}" : "amount not known", "##{l.source_id}" ].compact.join(" | ")
        end
        puts "#{company.code}: #{list.empty? ? 'nothing lost' : "#{list.size} lost"}"
      end
    end
    puts "Total: #{total}"
  end

  desc "List School Bus plans whose riders, fill, span or Summary a confirmed bus request (or an old seed) left stale (COMPANY=code to limit); APPLY=1 corrects them"
  task stale_figures: :environment do
    scope = ENV["COMPANY"] ? Company.where(code: ENV["COMPANY"]) : Company.all
    apply = ENV["APPLY"] == "1"
    total = 0
    scope.order(:id).each do |company|
      list = ActsAsTenant.with_tenant(company) { Time.use_zone(company.timezone) { SchoolPlan.transaction { Plans::StaleFigures.call(apply:) } } }
      total += list.size
      list.each { puts "#{company.code} | #{it}" }
      puts "#{company.code}: #{list.empty? ? 'all up to date' : "#{list.size} #{apply ? 'corrected' : 'stale'}"}"
    end
    puts "Total: #{total}#{' (nothing written: APPLY=1 to correct)' if !apply && total.positive?}"
  end
end
