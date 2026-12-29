# V9-R2: trips in dated revisions. How to rehearse on a copy of the production DB: .notes/domains/trips.md § Revisions.
namespace :trip_revisions do
  each_company = lambda do |&work|
    Company.find_each { |company| ActsAsTenant.with_tenant(company) { Time.use_zone(company.timezone) { work.call(company) } } }
  end

  desc "Fill what has no revision yet, and the digests of future runs (the migrations' data steps; safe to run twice)"
  task fill: :environment do
    TripRevisions::Fill.call.each { |what, n| puts "#{what}: #{n}" }
    each_company.call { |c| puts "#{c.code}: #{TripRevisions::Digests.call} digests" }
  end

  desc "Turn Every Run From changes into revisions (migration 20261228160400; safe to run twice)"
  task from_time_changes: :environment do
    each_company.call { |c| puts "#{c.code}: #{TripRevisions::FromTimeChanges.call} revisions" }
  end

  desc "Check that every trip and run has its revision (changes nothing)"
  task check: :environment do
    each_company.call do |c|
      problems = TripRevisions::Check.call
      puts "#{c.code}: #{problems.empty? ? 'all well' : ''}"
      problems.each { puts "  #{it}" }
    end
  end

  desc "Way back to the version before: write the revisions into the old trips columns (only while every trip has one)"
  task copy_back: :environment do
    puts "#{TripRevisions::CopyBack.call} trips"
  end
end
