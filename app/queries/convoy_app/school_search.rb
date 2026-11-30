# Child form › School (C6): Convoy's school directory searched as the parent types. From 2 letters; every typed word must
# start a word of the school's name or other names (dots / apostrophes ignored); first 6 by name + the total. Each school
# carries the levels the Level field offers: the levels of a company school with that name (School Bus › School Levels),
# else DEFAULT_LEVELS. typed = what saving the text as typed (Add "…") would do: a listed school, a name Convoy matched
# to a listed school, or a name that waits in Schools to Check.
module ConvoyApp
  class SchoolSearch
    DEFAULT_LEVELS = (1..6).map { "Primary #{it}" }.freeze
    MIN_LENGTH = 2
    LIMIT = 6

    def initialize(query)
      @query = query.to_s.squish
    end

    def call
      return { rows: [], count: 0, typed: nil } if DirectorySchool.words_of(@query).join.length < MIN_LENGTH

      scope = DirectorySchool.matching(@query)
      rows = scope.order(:name, :id).limit(LIMIT).to_a
      levels = self.class.levels_for(rows.map(&:name))
      { rows: rows.map { { id: it.id, name: it.name, levels: levels[it.name.downcase] || DEFAULT_LEVELS } }, count: scope.count, typed: }
    end

    # { "lower name" => [levels] } from the schools of active companies with these names (read across companies on
    # purpose: the oldest school of a name wins).
    def self.levels_for(names)
      return {} if names.empty?

      ActsAsTenant.without_tenant do
        schools = School.where(company_id: Company.active.select(:id)).where("LOWER(name) IN (?)", names.map(&:downcase)).order(:id).to_a
        levels = SchoolLevel.where(school_id: schools.map(&:id)).order(:position).group_by(&:school_id)
        schools.uniq { it.name.downcase }.to_h { [ it.name.downcase, levels[it.id]&.map(&:name).presence ] }.compact
      end
    end

    private

    def typed
      pick = SchoolChecks.resolve(@query)
      same = pick.directory_school if pick.check&.same?
      { name: pick.name, listed: pick.directory_school.present? && !same, same_as: same && { id: same.id, name: same.name },
        note: same ? "Convoy checked this name: it is #{same.name}. We will save it as that." : (SchoolCheck::NOT_LISTED_NOTE unless pick.directory_school) }
    end
  end
end
