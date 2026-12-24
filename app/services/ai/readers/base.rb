# A reader: what to ask Claude for one kind of document, the schema of the reply and how to clean it.
# Fixed prompts use the class macros; a reader whose prompt depends on the company (Clients, Vehicle Types) overrides
# #instructions. Readers run inside the company (DocumentReadJob).
module Ai
  module Readers
    class Base
      class << self
        attr_reader :fixed_instructions, :schema, :effort

        def ask(text) = @fixed_instructions = text.squish
        def reply(schema) = @schema = schema
        def thinking(effort) = @effort = effort

        # options: the read's own settings (trip_fill: prefer, context); watch: see Ai::Extract (V8-E2).
        def read(attachment: nil, text: nil, options: {}, watch: nil)
          reader = new(**options)
          watch&.reader = reader
          result = Ai::Extract.call(instructions: reader.instructions, schema: reader.schema, attachment:, text: reader.input(text),
                                    effort: effort || :medium, watch:)
          [ reader.clean(result.data.with_indifferent_access), result ]
        end
      end

      def initialize(**)
        super()
      end

      def instructions = self.class.fixed_instructions
      def schema = self.class.schema

      # V8-E2: what the answer has shown so far, for the thinking panel (`progress.found`). `partial` = the complete part of
      # the streamed JSON (Ai::PartialJson), as Claude wrote it (not cleaned yet). Default: the filled text fields and the
      # number of items in each list; readers with a better line override it.
      def progress(partial)
        return {} unless partial.is_a?(Hash)

        partial.each_with_object({}) do |(k, v), out|
          next if k.start_with?("is_")

          if v.is_a?(Array) then out[k] = v.size if v.any?
          elsif v.is_a?(String) || v.is_a?(Numeric) then out[k] = v if v.present? && v != 0
          end
        end.symbolize_keys
      end

      # The text sent after the instructions (a pasted message).
      def input(text) = text

      private

      def str(v) = v.to_s.squish.presence
      def plate(v) = v.to_s.upcase.gsub(/[^A-Z0-9]/, "").presence

      def date(v)
        Date.iso8601(v.to_s).iso8601
      rescue Date::Error
        nil
      end

      def number(v)
        n = v.to_s.gsub(/[^\d.\-]/, "")
        n.match?(/\A-?\d+(\.\d+)?\z/) ? BigDecimal(n).round(2).to_s("F") : nil
      end

      # "84,210 km" -> 84210; "13 seats" -> 13
      def integer(v) = v.to_s.gsub(/(?<=\d)[,\s](?=\d{3})/, "")[/\d+/]&.to_i

      # "8am" is not expected (the prompt asks for HH:MM); "8.15" and "08:15" become "08:15".
      def time(v)
        m = v.to_s.match(/\A(\d{1,2})[:.](\d{2})/)
        m && format("%02d:%s", [ m[1].to_i, 23 ].min, m[2])
      end

      # Digits only; a Singapore number with +65 loses the country code.
      def phone(v)
        d = v.to_s.gsub(/\D/, "")
        return d[2..] if d.length == 10 && d.start_with?("65")

        d = "+#{d}" if d.present? && v.to_s.strip.start_with?("+")
        d.presence
      end
    end
  end
end
