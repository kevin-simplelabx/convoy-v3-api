# Per-company feature switches kept in Flipper (actor = the company), read and written like columns so the Company
# Settings endpoint and its JSON treat them as any other setting:
#
#   feature_switch :attendant_nric_files   # company.attendant_nric_files_enabled / _enabled? / _enabled = true
#
# A change is applied after the company is saved (enable_actor / disable_actor) and written to the company's audits as
# "<name>_enabled" [was, now], like a column change. Every switch is off until Convoy Admin turns it on.
module FeatureSwitches
  extend ActiveSupport::Concern

  class_methods do
    def feature_switch(name)
      attribute = :"#{name}_enabled"
      define_method(attribute) { Flipper.enabled?(name, self) }
      alias_method :"#{attribute}?", attribute
      define_method(:"#{attribute}=") { |value| (@feature_switch_changes ||= {})[name] = ActiveModel::Type::Boolean.new.cast(value) }
      after_save :apply_feature_switches unless _save_callbacks.any? { it.filter == :apply_feature_switches }
    end
  end

  private

  def apply_feature_switches
    changes = @feature_switch_changes
    @feature_switch_changes = nil
    changes&.each do |name, on|
      was = Flipper.enabled?(name, self)
      next if on.nil? || was == on

      on ? Flipper.enable_actor(name, self) : Flipper.disable_actor(name, self)
      audits.create!(action: "update", audited_changes: { "#{name}_enabled" => [ was, on ] })
    end
  end
end
