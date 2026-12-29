# Writes what an edit changed (Document.diff) onto another revision of the trip (V9-R2): a price, a vehicle, the bus
# attendant or a stop's pin has no date in Edit Trip, so it reaches every revision that still has runs to come. A stop, timing or
# student the other revision does not have is left out; nothing it has of its own is taken away.
module TripRevisions
  class Apply < ApplicationService
    # diff: what changed on `from` (the revision the edit was saved on); to: the revision that gets it.
    def initialize(diff:, from:, to:)
      @diff = diff
      @from = from
      @to = to
      @files = []
    end

    # The photos copied ([[from, to]], Files.copy).
    def call
      Copy.quietly do
        @diff.group_by { |key, _| key[0] }.each { |part, changes| send(:"write_#{part}", changes.map { |key, (_, now)| [ key, now ] }) }
      end
      @files
    end

    private

    # An end that differs from the edited trip's old one belongs to this revision's own times.
    def write_col(changes)
      values = changes.to_h { |(_, column), now| [ column, now ] }
      values.delete("end_time") unless @to.start_time == @from.start_time && @to.end_time == @diff.dig(%w[col end_time], 0)
      @to.assign_attributes(values)
      @to.save!(validate: false)
    end

    def write_stop(changes)
      changes.group_by { |(_, line), _| line }.each do |line, list|
        mine = @to.stops.find { it.line_id == line }
        theirs = @from.stops.find { it.line_id == line }
        next unless mine && theirs

        write_fields(mine, theirs, list) { |field| Document.route?([ "stop", line, field ]) }
      end
    end

    def write_student(changes)
      changes.group_by { |(_, key), _| key }.each do |key, list|
        mine = @to.stops.flat_map(&:students).find { it.key == key } or next
        mine.update_columns(list.to_h { |(_, _, field), now| [ field, now ] }.except("line", "name", "position")) # rubocop:disable Rails/SkipsModelValidations
      end
    end

    def write_run(changes)
      changes.each do |(_, line, field), now|
        next if Document.route?([ "run", line, field ])

        @to.runs.find { it.line_id == line }&.update!(field => now)
      end
    end

    def write_run_bus(changes)
      changes.each do |(_, line, slot_no), now|
        run = @to.runs.find { it.line_id == line } or next
        slot = run.slots.find { it.slot_no == slot_no }
        next slot&.destroy! if now.nil?

        (slot || run.slots.build(slot_no:, company_id: run.company_id)).update!(vehicle_id: now[0], unassigned: now[1])
      end
    end

    def write_bus(changes)
      changes.each do |(_, slot_no), now|
        slot = @to.vehicle_slots.find { it.slot_no == slot_no }
        next slot&.destroy! if now.nil?

        (slot || @to.vehicle_slots.build(slot_no:)).update!(vehicle_id: now[0], price: now[1])
      end
    end

    def write_need(changes)
      changes.each do |(_, type_id), count|
        row = @to.vehicle_requirements.find { it.vehicle_type_id == type_id }
        next row&.destroy! if count.nil?

        (row || @to.vehicle_requirements.build(vehicle_type_id: type_id)).update!(count:)
      end
    end

    def write_price(changes)
      changes.each do |(_, direction, line, slot_no), amount|
        run = line && @to.runs.find { it.line_id == line }
        next if line && run.nil?

        cell = @to.price_cells.find { it.direction == direction && it.trip_run_id == run&.id && it.slot_no == slot_no }
        next cell&.destroy! if amount.nil?

        (cell || @to.price_cells.build(direction:, trip_run: run, slot_no:)).update!(amount:)
      end
    end

    # Runs That Move Together: the edited trip's groups, for the timings this revision has.
    def write_groups(changes)
      slots = @to.runs.flat_map { |r| r.slots.map { [ [ r.line_id, it.slot_no ], it ] } }.to_h
      TripRunSlot.where(id: slots.values.map(&:id)).update_all(trip_run_group_id: nil) # rubocop:disable Rails/SkipsModelValidations
      @to.run_groups.destroy_all
      changes.last.last.each do |members|
        here = members.filter_map { slots[it] }
        next if here.size < 2

        TripRunSlot.where(id: here.map(&:id)).update_all(trip_run_group_id: @to.run_groups.create!.id) # rubocop:disable Rails/SkipsModelValidations
      end
    end

    # Legs: one per kind; taken off, put on or changed as a whole (the standby's place and note; its minutes are route).
    def write_leg(kind, changes)
      mine = @to.legs.find { it.kind == kind }
      theirs = @from.legs.find { it.kind == kind }
      return mine&.destroy! if theirs.nil?

      fresh = mine.nil?
      mine ||= @to.legs.build(kind:)
      write_fields(mine, theirs, fresh ? Document.fields(theirs).map { |f, v| [ [ kind, f ], v ] } + [ [ [ kind, "photos" ], nil ] ] : changes) { false }
    end

    def write_standby(changes) = write_leg("standby", changes)
    def write_attendant_pickup(changes) = write_leg("attendant_pickup", changes)
    def write_attendant_dropoff(changes) = write_leg("attendant_dropoff", changes)

    def write_fields(mine, theirs, changes)
      values = changes.to_h { |key, now| [ key.last, now ] }
      photos = values.key?("photos")
      mine.assign_attributes(values.except("photos").reject { |field, _| yield(field) })
      mine.trip_revision = @to if mine.new_record?
      mine.save!(validate: false)
      copy_photos(mine, theirs) if photos
    end

    def copy_photos(mine, theirs)
      mine.photos.destroy_all
      theirs.photos.each { @files << [ it, Files.copy_row(it, mine) ] }
    end
  end
end
