# Dry Runs page (V4-D3): every company user reads it and downloads the CSV / photos; "use" actions change the original trip,
# so they follow the trip rules (a Convoy Admin is view only).
class DryRunPolicy < ApplicationPolicy
  def export? = true
  def use? = write?
end
