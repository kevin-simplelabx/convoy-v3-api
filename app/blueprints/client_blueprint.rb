class ClientBlueprint < ApplicationBlueprint
  fields :code, :kind, :name, :operator_id, :uen, :contact_name, :email, :billing_address, :on_time_allowance
  field(:phone) { |r| PhoneNormalizer.display(r.phone) }

  # List: pass users_count: { client_id => n } (Users column).
  field(:users_count, if: ->(_name, _c, options) { options.key?(:users_count) }) { |c, options| options[:users_count][c.id].to_i }

  view :full do
    # V7-G1: the Managed Operator that receives this transport company's commission (null = not linked yet).
    field(:operator) { |c| c.operator && { id: c.operator.id, name: c.operator.name } }
    field(:school) { |c| c.school && { id: c.school.id, name: c.school.name } }
    field(:school_calendar) { |c| c.school&.calendar && { id: c.school.calendar.id, name: c.school.calendar.name } }
    # Bookable Vehicles: [] = All Vehicle Types.
    field(:bookable_vehicle_type_ids) { |c| c.bookable_vehicle_types.map(&:vehicle_type_id).sort }
    # Cancellation Policy card (V3 F1): Company Policy or Own Policy and the sentence customers see; Edit opens
    # GET / PUT /clients/:id/cancellation_policy.
    field(:cancellation_policy) do |c|
      resolved = Cancellations::Policy.for_client(c)
      { own: resolved.source == "client", text: resolved.text(gst: Cancellations::Gst.current.on?) }
    end
    # Payment card (V3 F2): When They Pay and the Payment Terms; Billing Details opens GET / PATCH /finance/billing/:client_id.
    field(:payment) { |c| BookingPayments.client_card(c) }
    association :sites, blueprint: ClientSiteBlueprint
    association :end_customers, blueprint: ClientEndCustomerBlueprint
    association :pickup_points, blueprint: ClientPickupPointBlueprint
  end
end
