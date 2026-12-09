# Release notes for Convoy Admin > App Releases (Driver 1.0.0 + 1.0.1 live, Convoy App 1.0.1 draft). A release that exists is left alone,
# so notes edited in the screen survive a re-seed.
admin = User.find_by!(email: "admin@convoy.sg")
YAML.load_file(Rails.root.join("config/presets/app_releases.yml"), permitted_classes: [ Date ]).each do |row|
  next if AppRelease.exists?(app: row["app"], version: row["version"])

  AppReleases::Save.call(
    release: AppRelease.new,
    attributes: row.slice("version", "build", "release_date", "status").merge("app" => row["app"]).symbolize_keys,
    items: row["items"].map { it.symbolize_keys },
    user: admin
  )
end
