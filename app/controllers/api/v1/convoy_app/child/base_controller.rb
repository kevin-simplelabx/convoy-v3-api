# Base of child mode (/api/v1/app/child, Child Login): Bearer token of a child session ("cvc_…", ChildSession), never a
# parent's token, and a child token works nowhere else. Everything is the signed-in child's own data (by scoping).
module Api
  module V1
    module ConvoyApp
      module Child
        class BaseController < ApplicationController
          include ErrorHandling

          before_action :authenticate_child!

          private

          def authenticate_child!
            raise ErrorHandling::Unauthenticated unless current_child_session
          end

          def current_child_session
            return @current_child_session if defined?(@current_child_session)

            @current_child_session = ChildSession.for_token(request.authorization.to_s[/\ABearer\s+(\S+)\z/i, 1])&.tap(&:touch_used!)
          end

          def current_child = current_child_session.dependant

          # The child mode session: who is signed in, by whom, since when; server_time lets the phone correct its clock for
          # the boarding pass; time_format = the transport company's (the one the server's texts use). token / pass_key only right
          # after Child Sign-In.
          def render_child_session(session, token: nil, status: :ok)
            child = session.dependant
            render json: {
              data: {
                **(token ? { token:, token_type: "Bearer", pass_key: ::ConvoyApp::ChildLogin::Pass.key(session) } : {}),
                child: { id: child.id, name: child.name, first_name: child.first_name, level: child.level, school_name: child.school_name,
                         photo: child.decorate.photo_info },
                signed_in_by: { member_id: session.signed_in_by_id, name: session.signed_in_by_name },
                since: session.created_at.iso8601, device: session.device_name, server_time: Time.current.iso8601(3),
                time_format: ::ConvoyApp::Child.rider(child)&.company&.time_format || TimeText::DEFAULT
              }
            }, status:
          end
        end
      end
    end
  end
end
