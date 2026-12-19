# Convoy App splash taglines (V5-G1): the 183-line bank in bank order. A line that exists (by code) is left alone, so edits
# survive a re-seed.
YAML.load_file(Rails.root.join("config/presets/app_taglines.yml")).each_with_index do |row, index|
  AppTagline.find_or_create_by!(code: row["code"]) do |t|
    t.assign_attributes(row.slice("audience", "tagline", "reference", "min_age", "max_age", "signature").merge(position: index + 1))
  end
end
