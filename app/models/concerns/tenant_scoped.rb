# Company-owned records: scoped to the current company (acts_as_tenant). Each model declares its own `audited`
# (trip parts are audited with their trip, for Changes to This Trip).
module TenantScoped
  extend ActiveSupport::Concern

  included do
    # optional: the id is checked instead of loading the company for every record (nested rows saved together)
    acts_as_tenant :company, optional: true
    validates :company_id, presence: true, unless: :company_optional?
  end

  # A model with rows that belong to no company (the bell's Welcome line) says so by overriding this.
  def company_optional? = false
end
