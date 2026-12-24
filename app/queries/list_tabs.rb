# The tabs of a paged list, each an SQL condition on the list's scope: which tab was asked for, its rows, and the count of
# every tab over the whole list (one query, COUNT(*) FILTER, so tabs may overlap). Conditions are constant SQL written by
# the list's query class, never request text. Paging is Paginated#render_page.
class ListTabs
  def initialize(tabs, default: tabs.keys.first)
    @tabs = tabs
    @default = default
  end

  def key(param) = @tabs.key?(param.to_s) ? param.to_s : @default

  def filter(scope, key) = scope.where(Arel.sql(@tabs.fetch(key)))

  # { tab => rows of the scope (every filter but the tab) }
  def counts(scope)
    columns = @tabs.values.map { Arel.sql("COUNT(*) FILTER (WHERE #{it})") }
    values = scope.except(:includes, :preload, :order, :select).pick(*columns)
    @tabs.keys.zip(Array(values)).to_h
  end
end
