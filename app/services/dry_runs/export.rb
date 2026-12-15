require "csv"
require "zip" # rubyzip, already installed as a dependency of roo

# What a dry run collected, as files (V4-D3): a CSV of every stop, and a zip of every photo named "Stop n - name.jpg".
module DryRuns
  class Export
    HEADERS = [ "Stop", "Name", "Planned", "Driven", "Difference", "Photo asked", "Photos", "Driver note" ].freeze

    def initialize(record)
      @record = record
    end

    def filename(ext) = "Dry run #{@record.date.iso8601} #{safe(@record.dry.source_trip&.title || @record.trip.title)}.#{ext}"

    def csv
      CSV.generate do |out|
        out << HEADERS
        @record.stops.each do |row|
          out << [ row.number, cell(row.stop.name), planned(row), Clock.hm(row.arrived_min), difference(row), row.stop.photo_asked ? "Yes" : "No",
                   cell(row.photo ? photo_name(row) : nil), cell(row.note) ]
        end
      end
    end

    # Writes the zip to a temp file (every photo is read once, the file is streamed to the client) and returns it.
    def zip
      photos = @record.stops.select(&:photo)
      return nil if photos.empty?

      file = Tempfile.new([ "dry-run-photos", ".zip" ], binmode: true)
      Zip::OutputStream.open(file.path) do |zip|
        photos.each do |row|
          zip.put_next_entry(photo_name(row))
          zip.write(row.photo.photo.read)
        end
      end
      file
    end

    private

    def photo_name(row) = "Stop #{row.number} - #{safe(row.stop.name)}.#{row.photo.photo.file.extension.presence || 'jpg'}"
    def planned(row) = Clock.hm(row.planned_min) + (@record.estimated? ? " (est.)" : "")
    def difference(row) = row.diff && format("%+d min", row.diff)

    # Names for files and for the sheet's cells: no path characters.
    def safe(name) = name.to_s.gsub(%r{[\\/:*?"<>|\r\n]+}, " ").squish.truncate(80, omission: "")

    # Notes are typed by drivers: a cell that starts like a formula is kept as text when opened in a spreadsheet.
    def cell(value) = value.to_s.match?(/\A[=+\-@\t\r]/) ? "'#{value}" : value
  end
end
