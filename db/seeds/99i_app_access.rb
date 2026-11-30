# Convoy App Request Access (A5): Jason Lee (work-only account made on the Work tab, jason.lee@marinabaysands.com) asked for
# access. Marina Bay Sands is a SimpleDrive client with marinabaysands.com on Staff Access (sent, 97a), so the ask is routed
# to SimpleDrive (GET /access_requests). Alex Wong (mapletree.com.sg, no client anywhere) has not asked yet: his Send Request
# becomes a Convoy Company Lead.
jason = AppIdentity.find_by!(kind: "email", value: "jason.lee@marinabaysands.com").app_account
unless AccessRequest.exists?(app_account: jason)
  travel = 2.days.ago
  ConvoyApp::RequestAccess.call(account: jason, company_name: "Marina Bay Sands", message: "I work at the Expo office and take the evening shuttle.")
  AccessRequest.where(app_account: jason).update_all(created_at: travel, updated_at: travel) # rubocop:disable Rails/SkipsModelValidations
end
puts "Convoy App Request Access: Jason Lee -> #{AccessRequest.where(app_account: jason).map { it.company&.name || 'Convoy lead' }.join(', ')}"
