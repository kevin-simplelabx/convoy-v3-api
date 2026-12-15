# New company onboarding (V4-A5): Harbourline Coaches, a company Convoy Admin has just created: no vehicles, drivers, trips
# or pay, so the menu tour and the Get Started checklist start. Admin ops@harbourline.sg / Harbour123! (owner).
# started_empty is set only when the company is made here, so a re-run does not bring the checklist back after it was used.
unless Company.exists?(code: "HC")
  Companies::Create.call(params: { name: "Harbourline Coaches", short_name: "Harbourline", code: "HC", country: "SG", timezone: "Asia/Singapore" },
                         admin: { name: "Harbourline Ops", email: "ops@harbourline.sg", password: "Harbour123!" })
end
