# V8-D2: a School Run says which way it goes (to_school | home) instead of session am | pm. Old trips: am -> to_school,
# pm -> home. Breaking: no `session` alias. School Bus route plans keep AM / PM.
class RenameTripsSessionToDirection < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      rename_column :trips, :session, :direction
      execute "UPDATE trips SET direction = CASE direction WHEN 'am' THEN 'to_school' WHEN 'pm' THEN 'home' ELSE direction END"
    end
  end

  def down
    safety_assured do
      execute "UPDATE trips SET direction = CASE direction WHEN 'to_school' THEN 'am' WHEN 'home' THEN 'pm' ELSE direction END"
      rename_column :trips, :direction, :session
    end
  end
end
