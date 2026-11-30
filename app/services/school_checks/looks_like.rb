# Schools to Check › "Looks like: [listed school]" (HTML schchk.js near): the listed school sharing the longest word starts
# with the typed name, ignoring short words and "school" / "primary" ("St Stephen Bedok" → St. Stephen's School). Reads the
# directory once for a whole page.
module SchoolChecks
  class LooksLike
    SKIP = %w[school primary].freeze

    def initialize
      @rows = DirectorySchool.kept.order(:name).pluck(:id, :name, :name_key).map { |id, name, key| [ id, name, key.split(DirectorySchool::WORD_SPLIT) ] }
    end

    # { id, name } of the closest listed school, or nil.
    def for(name)
      words = DirectorySchool.key_of(name).split.select { it.length > 2 && SKIP.exclude?(it) }
      return if words.empty?

      best, score = nil, 0
      @rows.each do |id, row_name, row_words|
        hit = words.select { |w| row_words.any? { |y| y.start_with?(w) || (w.start_with?(y) && y.length > 3) } }.sum(&:length)
        best, score = { id:, name: row_name }, hit if hit > score
      end
      best
    end
  end
end
