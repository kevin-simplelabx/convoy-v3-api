require "rails_helper"

# Child mode WebSocket: only a child session subscribes; the socket closes once a parent signs the child out.
RSpec.describe ChildChannel do
  let(:household) { Household.create!(name: "Tan Family", postal: "460412", block: "412", street: "Bedok North Ave 2", billing_same: true) }
  let(:session) do
    child = household.dependants.create!(name: "Ethan Tan", birth_date: "2014-03-14", school_name: "St. Stephen's School", level: "Primary 6")
    ChildSession.new(dependant: child, signed_in_by_name: "Rachel Tan", device_digest: ChildSession.device_digest("p")).tap do |s|
      s.assign_token
      s.assign_pass_key
      s.save!
    end
  end

  it "streams the child's own signals and closes after Sign Out" do
    stub_connection(driver_jwt: nil, app_jwt: nil, child_session: session)
    subscribe
    expect(subscription).to have_stream_from(Realtime.child_stream(session.id))

    closed = []
    connection.define_singleton_method(:close) { |**opts| closed << opts } # the test stub has no socket to close
    subscription.send(:check_sign_in)
    expect(closed).to eq([])

    session.destroy!
    subscription.send(:check_sign_in)
    expect(closed.size).to eq(1)
  end

  it "rejects a socket without a child session" do
    stub_connection(driver_jwt: nil, app_jwt: nil, child_session: nil)
    subscribe
    expect(subscription).to be_rejected
  end
end
