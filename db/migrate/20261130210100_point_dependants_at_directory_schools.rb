# C6 + C7: a child's school is a directory school (directory_school_id) or a name the parent typed that waits in Schools to
# Check (school_check_id); school_name stays the name shown and matched with the companies' schools. dependants.school_id
# (a company school) is replaced: the parent never picks a company, only the school.
class PointDependantsAtDirectorySchools < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_reference :dependants, :directory_school, index: { algorithm: :concurrently }, foreign_key: { on_delete: :nullify, validate: false }
    add_reference :dependants, :school_check, index: { algorithm: :concurrently }, foreign_key: { on_delete: :nullify, validate: false }
    # No real users yet (WIP 30/11): nothing to move, the seeds pick directory schools.
    safety_assured { remove_reference :dependants, :school, index: true, foreign_key: { on_delete: :nullify } }
  end
end
