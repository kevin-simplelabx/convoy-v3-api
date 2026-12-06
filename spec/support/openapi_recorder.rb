# bin/rails api_docs:record (OPENAPI=1, parallel_rspec): records every API request the specs make into one part per process
# (tmp/openapi/parts/), which the task merges into tmp/openapi/examples.json, read by `bin/rails api_docs:openapi`.
return unless ENV["OPENAPI"]

module OpenapiRecording
  RECORDER = ApiDocs::Recorder.new

  def process(...)
    super.tap do
      spec = RSpec.current_example&.metadata&.dig(:rerun_file_path)&.delete_prefix("./")
      RECORDER.record(request, response, spec:) if request
    end
  end
end

ActionDispatch::Integration::Session.prepend(OpenapiRecording)

RSpec.configure do |config|
  config.after(:suite) { OpenapiRecording::RECORDER.write(ApiDocs::Recorder.part) }
end
