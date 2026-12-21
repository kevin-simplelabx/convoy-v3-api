# A row of HR > Drivers: { driver:, vehicle:, scheme:, vehicle_type: (of the bus), override:, warning: } from Pay::DriverList.
class PayDriverBlueprint < Blueprinter::Base
  field(:id) { |r| r[:driver].id }
  field(:name) { |r| r[:driver].name }
  field(:phone) { |r| r[:driver].phone_display }
  field(:photo) { |r| r[:driver].decorate.file_info(:photo, versions: [ :thumb ]) }
  field(:age) { |r| r[:driver].kyc_profile&.age }
  field(:vehicle) { |r| r[:vehicle] && { id: r[:vehicle].id, plate: r[:vehicle].plate } }
  field(:vehicle_type) { |r| r[:vehicle_type] && { id: r[:vehicle_type].id, name: r[:vehicle_type].name } }
  field(:scheme_today) { |r| r[:scheme] && { id: r[:scheme].id, name: r[:scheme].name } }
  field(:override_today) { |r| r[:override] && { id: r[:override].id, mode: r[:override].mode, vehicle_type: { id: r[:override].vehicle_type.id, name: r[:override].vehicle_type.name } } }
  field(:warning) { |r| r[:warning] }

  view :detail do
    # Newest start first. can_edit false = ended (read-only log; the FE offers Duplicate).
    field(:pay_schemes) do |r|
      r[:driver].pay_schemes.sort_by(&:starts_on).reverse.map do |a|
        { id: a.id, pay_scheme: { id: a.pay_scheme.id, name: a.pay_scheme.name }, starts_on: a.starts_on, ends_on: a.ends_on, tag: a.tag,
          set_by: a.set_by&.shown_name, set_at: a.set_at, can_edit: a.can_edit? }
      end
    end
    # Newest start first. missing_rate: the scheme in force on the override's start has no rates for its type.
    field(:rate_overrides) do |r|
      r[:driver].pay_rate_overrides.sort_by(&:starts_on).reverse.map do |a|
        scheme = Pay::DriverTerms.new(r[:driver], from: a.starts_on, to: a.starts_on).scheme_on(a.starts_on)
        missing = Pay::DriverList.missing_rate(scheme, a.vehicle_type_id)
        { id: a.id, mode: a.mode, vehicle_type: { id: a.vehicle_type.id, name: a.vehicle_type.name }, reason: a.reason, reason_label: a.reason_label,
          note: a.note, legacy: a.legacy, needs_reason: a.reason.nil? || (a.reason == "other" && a.note.nil?),
          starts_on: a.starts_on, ends_on: a.ends_on, tag: a.tag, can_edit: a.can_edit?, can_end_now: a.can_end_now?,
          set_by: a.set_by&.shown_name, set_at: a.set_at, missing_rate: missing, warning: missing && Pay::DriverList.warning_text(missing) }
      end
    end
    field(:next_scheme_start) { |r| Pay::DriverList.next_start(r[:driver].pay_schemes) }
    field(:next_override_start) { |r| Pay::DriverList.next_start(r[:driver].pay_rate_overrides) }
    field(:min_start) { DriverPayScheme.min_start }
    field(:default_scheme) { PayScheme.kept.find_by(is_default: true)&.then { |s| { id: s.id, name: s.name } } }
  end
end
