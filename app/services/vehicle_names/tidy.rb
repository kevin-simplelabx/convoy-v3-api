# Make / Model as a log card prints them (all capitals) in their usual capitals: "HIACE COMMUTER" -> "HiAce Commuter".
# The whole text is looked up first, then each word (and each part of a hyphenated word): a known word, else a word with
# a digit or no vowel stays in capitals, else a capital first letter. Known = config/presets/vehicle_name_words.yml plus
# the mixed-case words already typed on the company's other vehicles (per field), which win over the list.
module VehicleNames
  class Tidy < ApplicationService
    WORDS = YAML.load_file(Rails.root.join("config/presets/vehicle_name_words.yml")).freeze
    KINDS = %i[make model].freeze

    def initialize(text, kind:)
      raise ArgumentError, "kind must be one of #{KINDS}" unless KINDS.include?(kind)

      @text = text.to_s.squish
      @kind = kind
    end

    def call
      return "" if @text.blank?

      known[@text.downcase] || @text.split.map { word(it) }.join(" ")
    end

    private

    def word(w)
      return known[w.downcase] if known[w.downcase]
      return w.upcase if w.match?(/\d/) || !w.match?(/[aeiouy]/i)

      w.split("-").map { |part| known[part.downcase] || capitalise(part) }.join("-")
    end

    def capitalise(part) = part.length <= 1 ? part.upcase : part[0].upcase + part[1..].downcase

    def known
      @known ||= begin
        list = WORDS["codes"] + WORDS["makes"] + WORDS["makes"].flat_map(&:split) + WORDS["model_words"]
        list.index_by(&:downcase).merge(learnt)
      end
    end

    # Words typed with mixed capitals on this company's vehicles ("HiAce", "eCitaro").
    def learnt
      return {} unless ActsAsTenant.current_tenant

      Vehicle.kept.where.not(@kind => [ nil, "" ]).distinct.pluck(@kind).flat_map(&:split)
             .select { it.match?(/[a-z]/) && it[1..].match?(/[A-Z]/) }.index_by(&:downcase)
    end
  end
end
