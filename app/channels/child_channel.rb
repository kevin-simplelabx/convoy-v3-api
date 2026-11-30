# Convoy App child mode (Child Login): the signed-in child's own signals (Realtime.child_stream): notifications_changed when
# a bell row is written (refetch Home and the bell); a parent's Sign Out closes the socket. Subscribe with { channel: "ChildChannel" }.
class ChildChannel < ApplicationCable::Channel
  def subscribed
    session = connection.child_session or return reject

    stream_from Realtime.child_stream(session.id)
  end
end
