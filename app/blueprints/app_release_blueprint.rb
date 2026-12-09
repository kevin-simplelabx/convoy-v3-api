# Convoy Admin > App Releases row: every language of every highlight (the page edits and previews them).
class AppReleaseBlueprint < Blueprinter::Base
  identifier :id
  fields :app, :version, :build, :release_date, :status, :created_at, :updated_at
  field(:app_label) { |r| AppRelease::APPS[r.app] }
  field(:live) { |r| r.live? }
  field(:created_by) { |r| r.created_by&.name }
  field(:updated_by) { |r| r.updated_by&.name }
  field(:highlights_count) { |r| r.items.size }
  field(:summary) { |r| r.items.map(&:title_en).join(" · ") }
  # Languages written for every highlight, and the line the list shows
  field(:languages) { |r| written_languages(r) }
  field(:languages_label) do |r|
    langs = written_languages(r)
    langs.size == AppReleaseItem::LANGUAGES.size ? langs.map { AppReleaseItem::LANGUAGE_LABELS[it] }.join(", ") : "English only in places"
  end
  field(:items) do |r|
    r.items.map { |i| i.slice(:position, :icon, *AppReleaseItem::TEXT_COLUMNS).merge(icon_label: AppReleaseItem::ICONS[i.icon]) }
  end

  def self.written_languages(release)
    AppReleaseItem::LANGUAGES.keys.select { |l| release.items.any? && release.items.all? { |i| i.written_in?(l) } }
  end
end
