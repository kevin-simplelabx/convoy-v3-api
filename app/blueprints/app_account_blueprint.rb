# The signed-in person in the Convoy App (session, Account header, Create Your Account). Render a decorated account.
# needs_identity: no mobile or email left (moved to another account) -> banner "Add a mobile or email to keep this account".
# login: the Log-in card and the Secure-your-account card on Home. Pass jwt: (the current sign-in) for this_phone (Face ID
# switch, how it signed in).
class AppAccountBlueprint < Blueprinter::Base
  identifier :id
  fields :first_name, :last_name, :name_order, :display_name, :time_format, :delete_requested_at

  field(:profile_complete) { |a| a.profile_complete? }
  field(:needs_identity) { |a| a.needs_identity? }
  field(:photo) { |a| a.photo_info }
  field(:notifications) { |a| { push: a.notify_push, sms: a.notify_sms, email: a.notify_email } }
  field(:login) { |a| a.login_info }
  field(:this_phone, if: ->(_name, _a, options) { options[:jwt] }) do |_a, options|
    { biometric: options[:jwt].app_phone&.biometric? || false, sign_in_method: options[:jwt].sign_in_method }
  end
  field(:identities) { |a| a.identities.map { { id: it.id, kind: it.kind, tag: it.tag, value: it.value, display: it.display } } }
end
