# OpenAPI file for Apidog: .api-documents/convoy-v3-api.openapi.json
#   bin/rails api_docs:record    run the request specs (parallel) and record their requests / responses (tmp/openapi/examples.json)
#   bin/rails "api_docs:record[spec/requests/fleet,spec/requests/trips_spec.rb]"
#                                re-record only these files / folders; the other files' examples stay
#   bin/rails api_docs:probe     GET every endpoint against the development seed data (tmp/openapi/probe.json)
#   bin/rails api_docs:openapi   build the file from routes + .api-documents/**/*.md + recorded examples
#   bin/rails api_docs:all       all three
# Only the docs changed: api_docs:openapi alone. Needs the parallel test databases (.notes/testing.md).
namespace :api_docs do
  desc "Record API examples from the request specs (all, or the given spec files / folders)"
  task record: :environment do |_task, args|
    paths = args.extras.presence
    spec_files = paths&.flat_map do |path|
      path = path.sub(/:\d+\z/, "")
      File.directory?(path) ? Dir[File.join(path, "**/*_spec.rb")] : [ path ]
    end&.map { it.delete_prefix("./") }
    abort "No spec files in #{paths.join(', ')}" if spec_files&.empty?

    FileUtils.rm_rf(ApiDocs::Recorder::PARTS)
    # This run would leave only its own files in the runtime log the full suite splits files by: keep the old log.
    runtime_log = Rails.root.join("tmp/parallel_runtime_rspec.log")
    saved = runtime_log.read if runtime_log.exist?
    begin
      # bin/rails sets RAILS_ENV=development and dotenv loads DATABASE_URL (the development DB) and OSRM_URL (specs expect no road
      # service: straight lines): keep them from the specs.
      env = { "OPENAPI" => "1", "RAILS_ENV" => "test", "DATABASE_URL" => nil, "QUEUE_DATABASE_URL" => nil, "OSRM_URL" => nil }
      passed = system(env, "bundle", "exec", "parallel_rspec", *(spec_files || [ "spec/requests" ]))
    ensure
      File.write(runtime_log, saved) if saved
    end
    # Failing specs still recorded their other requests: merge, then fail the task.
    ApiDocs::Recorder.merge(spec_files:)
    abort "Some request specs failed (examples merged anyway)" unless passed
  end

  desc "GET every endpoint against the development seed data"
  task probe: :environment do
    ApiDocs::Probe.call
  end

  desc "Build .api-documents/convoy-v3-api.openapi.json"
  task openapi: :environment do
    Rails.application.eager_load!
    file = Rails.root.join(".api-documents/convoy-v3-api.openapi.json")
    spec = ApiDocs::OpenApiBuilder.call
    File.write(file, JSON.pretty_generate(spec.as_json))
    count = spec[:paths].sum { |_path, ops| ops.size }
    puts "#{count} operations in #{spec[:tags].size} resources → #{file.relative_path_from(Rails.root)}"
  end

  desc "Record examples (specs + probe), then build the OpenAPI file"
  task all: %i[record probe openapi]
end
