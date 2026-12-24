# A driver (own or operator) given new work must not be suspended by Convoy (V5-A4). Only a change of the driver is
# checked, so rows made before the suspension can still be edited.
#   validates :driver, assignable_driver: true
class AssignableDriverValidator < ActiveModel::EachValidator
  MESSAGE = "is suspended by Convoy and cannot be given trips".freeze

  def validate_each(record, attribute, driver)
    return unless driver&.account_suspended?
    return unless record.will_save_change_to_attribute?(record.class.reflect_on_association(attribute).foreign_key)

    record.errors.add(attribute, :suspended, message: "#{driver.name} #{MESSAGE}. Pick another driver")
  end
end
