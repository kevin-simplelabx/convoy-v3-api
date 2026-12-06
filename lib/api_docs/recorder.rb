# Collects API calls (route, params, status, JSON body) as examples for the OpenAPI file; see ApiDocs::OpenApiBuilder.
# Spec examples carry the spec file that made them, so a partial run replaces only its own files' examples (Recorder.merge).
module ApiDocs
  class Recorder
    SPECS = Rails.root.join("tmp/openapi/examples.json")
    PROBE = Rails.root.join("tmp/openapi/probe.json")
    PARTS = Rails.root.join("tmp/openapi/parts")
    MAX_ITEMS = 2

    attr_reader :examples

    # One part per parallel_tests process (TEST_ENV_NUMBER is "" for the first, "2".."n" for the others).
    def self.part = PARTS.join("examples#{ENV['TEST_ENV_NUMBER']}.json")

    # Folds the parts of a run into SPECS. A full run replaces SPECS; a run of some spec files replaces only the examples
    # those files made (and drops the ones of deleted spec files).
    def self.merge(spec_files: nil)
      fresh = Dir[PARTS.join("*.json")].each_with_object(Hash.new { |h, k| h[k] = [] }) do |file, out|
        JSON.parse(File.read(file)).each { |key, list| out[key].concat(list) }
      end
      raise "No recorded parts in #{PARTS.relative_path_from(Rails.root)}" if fresh.empty?

      if spec_files && SPECS.exist?
        rerun = spec_files.to_set
        kept = JSON.parse(SPECS.read).transform_values do |list|
          list.reject { rerun.include?(it["spec"]) || (it["spec"] && !Rails.root.join(it["spec"]).exist?) }
        end
        fresh.each { |key, list| (kept[key] ||= []).concat(list) }
        fresh = kept.reject { |_key, list| list.empty? }
      end
      # Spec file order (as a serial run), whatever process ran it: the builder lists params in the order it first sees them.
      fresh = fresh.sort.to_h { |key, list| [ key, list.sort_by.with_index { |ex, i| [ ex["spec"].to_s, i ] } ] }
      new.tap { it.examples.replace(fresh) }.write(SPECS)
      FileUtils.rm_rf(PARTS)
    end

    def initialize
      @examples = Hash.new { |h, k| h[k] = [] }
      @seen = Set.new
    end

    # An example is kept only when it adds a shape not seen yet for its route and spec file (status, param / body keys,
    # response keys and value types): the builder reads the union of keys and types, so repeats add nothing.
    def record(request, response, spec: nil)
      pattern = request.route_uri_pattern
      return unless pattern&.start_with?("/api/v1")

      key = "#{request.method} #{pattern.delete_suffix('(.:format)')}"
      example = {
        spec:,
        query: clean(request.query_parameters),
        body: unwrap(clean(request.request_parameters.except(*request.path_parameters.keys.map(&:to_s)))),
        multipart: request.media_type == "multipart/form-data",
        status: response.status,
        response: parse(response)
      }.compact
      return unless @seen.add?([ key, spec, signature(example) ])

      examples[key] << example
    end

    def write(file)
      FileUtils.mkdir_p(file.dirname)
      File.write(file, JSON.pretty_generate(examples))
      puts "OpenAPI examples: #{examples.size} routes → #{file.relative_path_from(Rails.root)}"
    end

    private

    def signature(example)
      [ example[:status], example[:multipart], shape(example[:query]), shape(example[:body]), shape(example[:response]) ].hash
    end

    # { "a" => [ { "b" => 1, "c" => nil } ] } → ["a[].b:Integer", "a[].c:NilClass"]
    def shape(value, path = "")
      case value
      when Hash then value.empty? ? [ "#{path}:{}" ] : value.flat_map { |k, v| shape(v, "#{path}.#{k}") }.uniq.sort
      when Array then value.empty? ? [ "#{path}:[]" ] : value.flat_map { shape(it, "#{path}[]") }.uniq.sort
      else [ "#{path}:#{value.class}" ]
      end
    end

    def parse(response)
      return if response.body.blank? || !response.media_type.to_s.include?("json")

      trim(JSON.parse(response.body))
    rescue JSON::ParserError
      nil
    end

    def clean(value)
      case value
      when Hash then value.to_h { |k, v| [ k.to_s, clean(v) ] }
      when Array then value.map { clean(it) }
      when ActionDispatch::Http::UploadedFile, Rack::Test::UploadedFile then { "__file" => value.original_filename }
      else value
      end
    end

    # Rails' params wrapper copies a JSON body under the controller's key ({ email, session: { email } }): drop the copy.
    def unwrap(body)
      body.reject { |key, value| value.is_a?(Hash) && body.size > 1 && value.all? { |k, v| k != key && body[k] == v } }
    end

    # Lists keep their first rows only, so examples stay readable.
    def trim(value)
      case value
      when Hash then value.transform_values { trim(it) }
      when Array then value.first(MAX_ITEMS).map { trim(it) }
      else value
      end
    end
  end
end
