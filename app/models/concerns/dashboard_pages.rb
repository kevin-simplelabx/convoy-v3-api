# Dashboard layout pages [{ name, items: [{ widget, x, y, cols, rows }] }] on the 8-column grid, up to 6 pages: the check
# shared by a user's layout and a role's layout, and the cleaning of what the screen sends.
module DashboardPages
  extend ActiveSupport::Concern

  # Pages as sent by the screen, kept to the cards the given block allows, with numbers for x / y / cols / rows.
  def self.clean(pages)
    Array(pages).map do |p|
      p = p.respond_to?(:permit) ? p.permit(:name, items: %i[widget x y cols rows]).to_h : p.to_h.stringify_keys
      items = Array(p["items"]).map { it.to_h.stringify_keys }.select { Dashboard::Catalogue::WIDGETS.key?(it["widget"]) && yield(it["widget"]) }
      { "name" => p["name"].to_s.strip, "items" => items.map { |it| it.slice("widget").merge(%w[x y cols rows].to_h { |k| [ k, it[k].to_i ] }) } }
    end
  end

  private

  def pages_shape
    list = Array(pages)
    return errors.add(:pages, "can be 1 to #{Dashboard::Catalogue::MAX_PAGES}") unless list.size.between?(1, Dashboard::Catalogue::MAX_PAGES)

    list.each_with_index do |p, i|
      errors.add(:pages, "Page #{i + 1} needs a name") if p["name"].to_s.strip.empty?
      Array(p["items"]).each do |it|
        unless Dashboard::Catalogue::WIDGETS.key?(it["widget"]) && it["x"].to_i >= 0 && it["cols"].to_i.between?(1, 8) &&
               it["x"].to_i + it["cols"].to_i <= 8 && it["rows"].to_i.between?(1, 6) && it["y"].to_i >= 0
          errors.add(:pages, "Page #{i + 1} has a widget out of the grid")
        end
      end
    end
  end
end
