# Fuel Companies window saved at once: rows [{ id?, name, kind }] in order. A row with an id renames / retypes that
# company, one without adds it, one left out is deleted unless an entry uses it.
module FuelCompanies
  class Save < ApplicationService
    def initialize(rows:)
      # :at is the row's place in the list sent, for the error field (blank new rows are dropped).
      @rows = Array(rows).map.with_index { |r, at| r.to_h.symbolize_keys.merge(name: r[:name].to_s.squish, at:) }
                         .reject { |r| r[:name].blank? && r[:id].blank? }
    end

    def call
      check_names!

      FuelCompany.transaction do
        current = FuelCompany.all.index_by(&:id)
        keep = @rows.filter_map { |r| r[:id].presence&.to_i }
        gone = current.except(*keep).values
        used = FuelEntry.where(fuel_company_id: gone.map(&:id)).group(:fuel_company_id).count
        gone.each do |c|
          n = used[c.id].to_i
          raise Error, "#{c.name} is used by #{n} #{'entry'.pluralize(n)}, so it can't be deleted. Keep it in the list" if n.positive?

          c.destroy!
        end
        current.slice(*keep).each_value { |c| c.update_columns(name: "__#{c.id}") }
        @rows.each_with_index.map do |r, i|
          company = r[:id].present? ? current.fetch(r[:id].to_i) : FuelCompany.new
          company.update!(name: r[:name], kind: r[:kind].presence || company.kind, position: i)
          company
        end
      end
    end

    private

    def check_names!
      names = @rows.map { |r| r[:name].downcase }
      blank = @rows.find { |r| r[:name].blank? }
      raise Error.new("Give every company a name", field: "companies[#{blank[:at]}].name") if blank

      twice = names.each_index.find { |i| names.index(names[i]) < i }
      return unless twice

      row = @rows[twice]
      raise Error.new("Two companies are named #{row[:name]}. Give each company a different name", field: "companies[#{row[:at]}].name")
    end
  end
end
