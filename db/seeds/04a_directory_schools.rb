# Convoy's school directory (C6): the 46 Singapore schools of the Convoy App prototype (SG_SCH, same as Convoy OS
# schchk.js DIR). No country. Company schools join on their own (School#list_in_directory); 99j adds those made before
# the directory existed. Idempotent (by tidied name).
SEED_DIRECTORY_SCHOOLS = [
  "Admiralty Primary School", "Ai Tong School", "Anchor Green Primary School", "Anderson Primary School", "Ang Mo Kio Primary School",
  "Anglo-Chinese School (Junior)", "Anglo-Chinese School (Primary)", "Bedok Green Primary School", "Bendemeer Primary School",
  "Blangah Rise Primary School", "Bukit Panjang Primary School", "Bukit Timah Primary School", "Canberra Primary School",
  "Casuarina Primary School", "CHIJ Our Lady of Good Counsel", "CHIJ St. Nicholas Girls' School", "Chongfu School",
  "Clementi Primary School", "Damai Primary School", "East Spring Primary School", "Edgefield Primary School", "Fengshan Primary School",
  "Fairfield Methodist School (Primary)", "Gongshang Primary School", "Henry Park Primary School", "Kong Hwa School",
  "Maris Stella High School (Primary)", "Nan Hua Primary School", "Nanyang Primary School", "Opera Estate Primary School",
  "Pei Hwa Presbyterian Primary School", "Punggol Green Primary School", "Raffles Girls' Primary School", "Red Swastika School",
  "Rosyth School", "Rulang Primary School", "St. Andrew's Junior School", "St. Hilda's Primary School", "St. Joseph's Institution Junior",
  "St. Stephen's School", "Tampines Primary School", "Tao Nan School", "Temasek Primary School", "Telok Kurau Primary School",
  "Yu Neng Primary School", "Singapore Australia International School"
].freeze
# Other names found by the search (the note's example: "SSS").
SEED_DIRECTORY_OTHER_NAMES = { "St. Stephen's School" => [ "SSS" ], "Anglo-Chinese School (Junior)" => [ "ACS Junior" ],
                               "Anglo-Chinese School (Primary)" => [ "ACS Primary" ] }.freeze

SEED_DIRECTORY_SCHOOLS.each do |name|
  row = DirectorySchool.find_or_initialize_by(name_key: DirectorySchool.key_of(name))
  row.update!(name:, source: row.source || "seed", other_names: SEED_DIRECTORY_OTHER_NAMES.fetch(name, []), discarded_at: nil) if row.new_record? || row.discarded?
  row.update!(other_names: SEED_DIRECTORY_OTHER_NAMES[name]) if SEED_DIRECTORY_OTHER_NAMES.key?(name) && row.other_names.empty?
end
puts "School directory: #{DirectorySchool.kept.count} schools"
