# Schools to Check (C7): what a school name typed on a child means, and moving the children who carry a checked name.
module SchoolChecks
  # name = what the child is saved with; directory_school = the listed school (nil while the name waits or is not a school);
  # check = the Schools to Check row the child keeps (nil for a name nobody typed before: open_check makes it when the child
  # is saved); ask = true when this save adds an ask (the name still waits).
  Pick = Data.define(:name, :directory_school, :check, :ask)

  module_function

  # A name typed in the child form: a listed school (by tidied name or another name) is saved as that school; a name Convoy
  # matched to a listed school is saved as that school; Not a School stays as typed; anything else waits in Schools to Check.
  def resolve(typed)
    name = typed.to_s.squish
    if (row = DirectorySchool.listed(name))
      return Pick.new(name: row.name, directory_school: row, check: nil, ask: false)
    end

    check = SchoolCheck.find_by(key: DirectorySchool.key_of(name))
    target = check&.directory_school if check&.same? || check&.added?
    return Pick.new(name: target.name, directory_school: target, check:, ask: false) if target&.kept?
    return Pick.new(name:, directory_school: nil, check:, ask: false) if check&.not_school?

    Pick.new(name:, directory_school: nil, check:, ask: true)
  end

  # The waiting row for this name (made on the first ask; two parents at once get the same row).
  def open_check(name)
    SchoolCheck.create_or_find_by!(key: DirectorySchool.key_of(name)) { it.name = name }
  end

  # Children saved with this check's name move to the listed school (name too, so the companies' schools match it). Each
  # child is saved (audited in its Family's history).
  def move_children(check, row)
    check.dependants.find_each do |dep|
      dep.update!(directory_school: row, school_name: row.name) unless dep.directory_school_id == row.id && dep.school_name == row.name
    end
  end
end
