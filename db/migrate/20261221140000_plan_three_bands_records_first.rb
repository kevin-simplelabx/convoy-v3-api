# V6-E1 (note 2026-12-19-os-plan-costs-records-first): Plan Goals and Costs in three bus sizes, s (up to 15 seats), m (16–35)
# and b (36 and up), and records first. The small / big columns become s / b and an m column joins them; `target_mid` null = the
# 16–35 band follows `target_big`. A fixed line's Standard / From records choice becomes `use_records` (on by default; never on
# for LTA inspection and GPS, which no record keeps); energy and maintenance per km get their own switch on the settings row.
# Data step: the old "16 seats and up" figures (big) are copied into the new 16–35 band, and every line that can come from
# records starts with Use Records on (the new default). Nothing is released yet, so the columns are renamed in place.
class PlanThreeBandsRecordsFirst < ActiveRecord::Migration[8.1]
  def change
    safety_assured do # not released: Plan settings are only written by Goals and Costs (three tiny tables, one row set per company)
      remove_check_constraint :fleet_plan_settings, "target_small >= 0 AND target_big >= 0 AND stretch_pct >= 0", name: "fleet_plan_settings_amounts"
      add_column :fleet_plan_settings, :target_mid, :decimal, precision: 12, scale: 2
      add_column :fleet_plan_settings, :use_records_energy, :boolean, null: false, default: true
      add_column :fleet_plan_settings, :use_records_maintenance, :boolean, null: false, default: true
      add_check_constraint :fleet_plan_settings, "target_small >= 0 AND target_big >= 0 AND (target_mid IS NULL OR target_mid >= 0) AND stretch_pct >= 0",
                           name: "fleet_plan_settings_amounts"

      remove_check_constraint :fleet_plan_fixed_lines, "small_amount >= 0 AND big_amount >= 0", name: "fleet_plan_fixed_lines_amounts"
      remove_check_constraint :fleet_plan_fixed_lines, "source = 'standard' OR line NOT IN ('inspection', 'gps')", name: "fleet_plan_fixed_lines_records_lines"
      remove_check_constraint :fleet_plan_fixed_lines, "source IN ('standard', 'records')", name: "fleet_plan_fixed_lines_source"
      rename_column :fleet_plan_fixed_lines, :small_amount, :s_amount
      rename_column :fleet_plan_fixed_lines, :big_amount, :b_amount
      add_column :fleet_plan_fixed_lines, :m_amount, :decimal, precision: 12, scale: 2, null: false, default: 0
      add_column :fleet_plan_fixed_lines, :use_records, :boolean, null: false, default: true
      up_only do
        execute "UPDATE fleet_plan_fixed_lines SET m_amount = b_amount, use_records = line NOT IN ('inspection', 'gps')"
      end
      remove_column :fleet_plan_fixed_lines, :source, :string, null: false, default: "standard"
      add_check_constraint :fleet_plan_fixed_lines, "s_amount >= 0 AND m_amount >= 0 AND b_amount >= 0", name: "fleet_plan_fixed_lines_amounts"
      add_check_constraint :fleet_plan_fixed_lines, "use_records = false OR line NOT IN ('inspection', 'gps')", name: "fleet_plan_fixed_lines_records_lines"

      remove_check_constraint :fleet_plan_rates, "small_energy >= 0 AND small_maintenance >= 0 AND big_energy >= 0 AND big_maintenance >= 0", name: "fleet_plan_rates_amounts"
      rename_column :fleet_plan_rates, :small_energy, :s_energy
      rename_column :fleet_plan_rates, :small_maintenance, :s_maintenance
      rename_column :fleet_plan_rates, :big_energy, :b_energy
      rename_column :fleet_plan_rates, :big_maintenance, :b_maintenance
      add_column :fleet_plan_rates, :m_energy, :decimal, precision: 8, scale: 4, null: false, default: 0
      add_column :fleet_plan_rates, :m_maintenance, :decimal, precision: 8, scale: 4, null: false, default: 0
      up_only { execute "UPDATE fleet_plan_rates SET m_energy = b_energy, m_maintenance = b_maintenance" }
      change_column_default :fleet_plan_rates, :m_energy, from: 0, to: nil
      change_column_default :fleet_plan_rates, :m_maintenance, from: 0, to: nil
      add_check_constraint :fleet_plan_rates, "s_energy >= 0 AND s_maintenance >= 0 AND m_energy >= 0 AND m_maintenance >= 0 AND b_energy >= 0 AND b_maintenance >= 0",
                           name: "fleet_plan_rates_amounts"
    end
  end
end
