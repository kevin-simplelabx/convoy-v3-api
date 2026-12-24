# V7-G2: a School Run stop or student points at the school (trip_parties row) it is for. The trip form sends the
# school's client id (`school_client_id`); Trip#link_stop_schools turns it into the row before saving, since a school
# added in the same save has no row id yet. A school that leaves the trip leaves its stops / students without one.
module TripSchoolLink
  extend ActiveSupport::Concern

  included do
    belongs_to :school_party, class_name: "TripParty", foreign_key: :trip_party_id, optional: true, inverse_of: false
  end

  def school_client_id=(id)
    @school_client_given = true
    @school_client_id = id.presence&.to_i
  end

  # The school's client id: what the form sent, else the row's (read from the trip's loaded parties, no extra query).
  def school_client_id
    return @school_client_id if @school_client_given

    trip_party_id && school_trip&.parties&.find { it.id == trip_party_id }&.client_id
  end

  # by_client: {client_id => TripParty} of the trip's schools now.
  def link_school(by_client)
    if @school_client_given
      self.school_party = by_client[@school_client_id]
      @school_client_given = false
    elsif trip_party_id && by_client.values.none? { it.id == trip_party_id }
      self.school_party = nil
    end
  end
end
