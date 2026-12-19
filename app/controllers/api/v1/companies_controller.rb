# Transport companies: Convoy Admin opens and manages them; company users read their own and (with the Users permission)
# change Company Settings. Picking the country once stamps who and when; after that it is locked (country_requests).
module Api
  module V1
    class CompaniesController < BaseController
      skip_before_action :assign_tenant

      # GET /api/v1/companies — Convoy Admin: every company; others: their own. Convoy Admin also searches with a plain
      # ?q=text (name, code, UEN, email, contact) and sorts the Sign-ups tab with ?sort=newest (else by name).
      def index
        authorize Company
        companies = policy_scope(Company).includes(:country_set_by, pending_country_request: %i[company requested_by decided_by])
                                         .ransack(ransack_params).result
        companies = companies.search(params[:q]) if params[:q].is_a?(String)
        companies = params[:sort] == "newest" ? companies.order(created_at: :desc, id: :desc) : companies.order(:name)
        pagy, records = pagy(companies)
        render json: { data: CompanyBlueprint.render_as_hash(present(records), view: view_name, actor: current_user, **platform_options(records)),
                       meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages } }
      end

      def show
        render_company authorize(Company.find(params[:id]))
      end

      # POST /companies { company: {...}, admin: { name, email, password } } — Convoy Admin.
      def create
        authorize Company
        company = Companies::Create.call(params: permitted_attributes(Company), admin: params.expect(admin: %i[name email password]))
        render_company company, status: :created
      end

      def update
        company = authorize(Company.find(params[:id]))
        company.assign_attributes(permitted_attributes(company))
        company.assign_attributes(country_set_at: Time.current, country_set_by: current_user) if company.country_changed? && !current_user.convoy_admin?
        company.save!
        render_company company
      end

      private

      def view_name
        current_user.convoy_admin? ? :platform : :settings
      end

      def render_company(company, status: :ok)
        render_data company, CompanyBlueprint, view: view_name, actor: current_user, status:, **platform_options([ company ])
      end

      # Admin (the contact), schools, users, own vehicles and connected Driver accounts of each company (Convoy Admin
      # list), and the company opened for this sign-in. Only for the companies on the page.
      def platform_options(companies)
        return {} unless current_user.convoy_admin?

        ids = companies.map(&:id)
        owners = User.kept.where(company_id: ids, owner: true).order(:id).group_by(&:company_id)
                     .transform_values { |u| { name: u.first.name, email: u.first.email, mobile: u.first.mobile } }
        users = User.kept.where(company_id: ids).group(:company_id).count
        counts = ActsAsTenant.without_tenant do
          { schools: School.where(company_id: ids).group(:company_id).count,
            vehicles: Vehicle.kept.own.where(company_id: ids).group(:company_id).count,
            drivers: drivers_connected(ids) }
        end
        stats = ids.index_with do |id|
          { admin: owners[id], users: users[id], schools: counts[:schools][id], fleet_size: counts[:vehicles][id], drivers_connected: counts[:drivers][id] }
        end
        { stats:, current_id: current_jwt.company_id }
      end

      # Driver accounts connected (pending or active, own or operator driver) per company, each person once.
      def drivers_connected(ids)
        members = [ Driver, OperatorDriver ].map { it.kept.where(company_id: ids, status: %w[pending active]).where.not(driver_account_id: nil).select(:company_id, :driver_account_id) }
        DriverAccount.from("(#{members.map(&:to_sql).join(' UNION ')}) m").group("m.company_id").count("m.driver_account_id")
      end
    end
  end
end
