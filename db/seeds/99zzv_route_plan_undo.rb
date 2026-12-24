# V8-F1: Route Plans Undo / Redo. St. Stephen's School's AM plan in use has one step by ops@simpledrive.sg,
# "Lock or unlock AM 1" (AM 1 locked). Signed in as ops@, POST /plans/:id/undo { step: <its id> } unlocks AM 1 and
# answers meta.step undone: true; POST /plans/:id/redo { step } locks it again. Safe to run twice: the step is made
# again only when the plan changed since (another seed), so it can always be undone.

with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  plan = School.find_by!(name: "St. Stephen's School").plans.find_by(session: "am", in_use: true) or next
  am1 = plan.routes.find_by(number: 1) or next
  last = plan.steps.active.last
  next if last && last.user_id == ops.id && Plans::Snapshot.digest(Plans::Snapshot.take(plan)) == last.expect_digest

  Plans::Steps.clear(plan)
  am1.update!(locked: false)
  Plans::Steps.record(plan, "Lock or unlock #{am1.label}", user: ops) { am1.update!(locked: true) }
end
