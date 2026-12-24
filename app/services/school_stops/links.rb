# Stop Assignment tools. Select Riders: link riders (or every rider of a postal code) to a PUDO point by hand, as an
# alternative. Select Links › Remove: a hand link is deleted; a link that comes from the catchment is cut off for that
# rider (disconnected).
module SchoolStops
  module Links
    module_function

    def link(school, point, rids: [], postals: [], user: nil)
      raise ApplicationService::Error.new("Tick riders or enter postal codes to link", field: :rids) if rids.empty? && postals.empty?

      RiderPointLink.transaction do
        targets = rids.map { { rid: it } } + postals.map { { postal: it } }
        targets.each do |t|
          RiderPointLink.where(school:, stop_point: point, kind: "disconnected", **t).delete_all
          RiderPointLink.find_or_create_by!(school:, stop_point: point, kind: "alternative", **t) { it.created_by = user }
        end
      end
    end

    # Returns how many riders were unassigned (HTML `removeLinks`: a rider assigned to the point they are unlinked from).
    # A link is by rid, or by postal code for the whole code (every rider of that code at the school).
    def remove(school, links, user: nil)
      unassigned = 0
      RiderPointLink.transaction do
        links.each do |l|
          target = l[:rid].present? ? { rid: l[:rid] } : { postal: l[:postal].to_s.gsub(/\D/, "") }
          rids = target[:rid] ? [ target[:rid] ] : school.riders.where(postal: target[:postal]).distinct.pluck(:rid)
          unassigned += school.rider_assignments.where(rid: rids, stop_point_id: l[:point_id]).destroy_all.size
          hand = RiderPointLink.where(school:, stop_point_id: l[:point_id], kind: "alternative", **target)
          next hand.delete_all if hand.exists?

          RiderPointLink.find_or_create_by!(school:, stop_point_id: l[:point_id], kind: "disconnected", **target) { it.created_by = user }
        end
      end
      unassigned
    end
  end
end
