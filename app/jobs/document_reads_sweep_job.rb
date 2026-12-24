# V8-E2: fails reads still pending a little after their 150 s limit (a job that died or never ran), every minute.
# The poll does the same for one read (DocumentRead#expire_if_stuck!).
class DocumentReadsSweepJob < ApplicationJob
  queue_as :default

  def perform
    now = Time.current
    ActsAsTenant.without_tenant do
      DocumentRead.stuck.update_all(status: "failed", error: DocumentRead::TOO_LONG, finished_at: now, updated_at: now)
    end
  end
end
