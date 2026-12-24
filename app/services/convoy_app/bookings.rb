# Convoy App › Bookings: the booking accounts of a person and what each may see. Accounts (decision 2026-11-04):
#   Personal — one per active company that takes Personal bookings (`companies.accepts_personal_bookings`): bookings of
#     the person's Individual client there (made on the first booking, `clients.app_account_id`), paid in the app.
#   link — each accepted, not paused booking link (a client user of a school / company whose role may book): the
#     bookings that client user made (here or in the Client Portal), and the Pay Myself bookings made from it (they
#     belong to the person's Individual client at that company, `bookings.booked_via_client_user_id`).
#   added (V8-B3) — bookings added by their Booking ID (`app_booking_links`) show in the Personal account of their
#     company; a company that does not take Personal bookings then has a Personal account too, with can_book false.
# A person never sees another person's bookings: every list is one of these scopes, read inside the account's company
# and time zone (`within`). Account keys in the API: "personal-<company_id>", "link-<client_user_id>".
module ConvoyApp
  module Bookings
    TONES = { "pending" => "warning", "approved" => "info", "confirmed" => "success", "ongoing" => "warning", "changed" => "warning",
              "cxreq" => "warning", "completed" => "neutral", "not_completed" => "warning", "cancelled" => "danger", "rejected" => "danger" }.freeze
    LABELS = { "pending" => "Pending", "approved" => "Approved", "confirmed" => "Confirmed", "ongoing" => "In Progress", "changed" => "Changed",
               "cxreq" => "Cancel Requested", "completed" => "Completed", "not_completed" => "Trip Not Completed", "cancelled" => "Cancelled", "rejected" => "Declined" }.freeze
    TABS = { "current" => %w[confirmed ongoing approved], "pending" => %w[pending changed cxreq], "past" => %w[completed not_completed cancelled rejected] }.freeze
    # Booked less than this many days before the first day: the company first checks it has buses (HTML "short notice").
    SHORT_NOTICE_DAYS = 3

    # kind personal | link; client: the link's client, or the Individual client (nil before the first Personal booking).
    # can_book: New Booking works (false: a Personal account only for bookings added by their Booking ID).
    Account = Data.define(:key, :kind, :company, :client_user, :client, :app_account, :can_book) do
      def personal? = kind == "personal"
      def link? = kind == "link"
      def tc = company.decorate.display_name
      def org = personal? ? "Personal" : client.name

      def json
        { key:, kind:, org:, company: { id: company.id, name: tc, ops_phone: PhoneNormalizer.display(company.ops_phone) },
          role: personal? ? "Personal" : client_user.role_label, client: (link? ? { id: client.id, name: client.name } : nil),
          terms: personal? ? "prepaid" : "credit", can_book: }
      end
    end

    module_function

    def within(account, &) = Parents.within(account.company, &)

    # Every booking account of the person: Personal ones first, then links by organisation.
    def accounts(app_account, today: Date.current)
      personal(app_account) + links(app_account, today)
    end

    def account!(app_account, key) = accounts(app_account).find { it.key == key.to_s } || raise(ActiveRecord::RecordNotFound)

    # The person's bookings in this account. Inside `within`.
    def visible(account)
      if account.personal?
        added = ::Booking.where(id: AppBookingLink.where(app_account_id: account.app_account.id).select(:booking_id))
        return added unless account.client

        ::Booking.where(client_id: account.client.id, booked_via_client_user_id: nil).or(added)
      else
        mine = ::Booking.where(client_id: account.client.id, created_by_client_user_id: account.client_user.id)
        mine.or(::Booking.where(booked_via_client_user_id: account.client_user.id, created_by_app_account_id: account.app_account.id))
      end
    end

    # Another person's booking added by its Booking ID (V8-B3): in a Personal account, but not of the person's own
    # Individual client.
    def added?(account, booking)
      return false unless account.personal?

      client = booking.client
      !(client&.individual? && client.app_account_id == account.app_account.id && booking.booked_via_client_user_id.nil?)
    end

    # The account a booking id belongs to and the booking (inside that account's company), else 404.
    def find!(app_account, id)
      # The account the booking points to is tried first (only the order changes: each account still checks it is visible).
      client_id, via_id = ActsAsTenant.without_tenant { ::Booking.where(id:).pick(:client_id, :booked_via_client_user_id) }
      first = ->(a) { a.client&.id == client_id || (a.link? && a.client_user.id == via_id) ? 0 : 1 }
      accounts(app_account).each_with_index.sort_by { |a, i| [ first.(a), i ] }.each do |account, _|
        found = within(account) { visible(account).find_by(id:) }
        return [ account, found ] if found
      end
      raise ActiveRecord::RecordNotFound
    end

    # The person's Individual client at the account's company, made the first time. Inside `within`.
    def individual!(account)
      found = individual_of(account.app_account)
      return found if found

      person = account.app_account
      mobile = person.identities.find(&:mobile?)&.value
      email = person.identities.find { it.email? && it.personal? }&.value || person.identities.find(&:email?)&.value
      raise ApplicationService::Error, "Add a mobile number or an email to your account first" if mobile.nil? && email.nil?

      Client.transaction(requires_new: true) do
        Client.create!(kind: "individual", name: person.display_name, phone: mobile, email:, app_account_id: person.id, contact_name: person.display_name)
      end
    rescue ActiveRecord::RecordNotUnique
      individual_of(account.app_account) || raise
    end

    def individual_of(app_account) = Client.kept.individual.find_by(app_account_id: app_account.id)

    # Who books: the client user on a school / company account, else the person; their mobile.
    def booker(account)
      phone = account.app_account.identities.find(&:mobile?)&.display
      if account.link?
        { name: account.client_user.name, role: account.client_user.title.presence, phone:, email: account.client_user.email }
      else
        email = account.app_account.identities.find { it.email? && it.personal? } || account.app_account.identities.find(&:email?)
        { name: account.app_account.display_name, role: nil, phone:, email: email&.value }
      end
    end

    # How Personal bookings are paid (Finance Settings: card with a fee in %, PayNow). Inside `within`.
    def payment_options
      s = FinanceSetting.current
      [ (Payments::Option.new(key: "card", label: "Card", icon: Payments::ICONS["card"], fee_kind: s.booking_card_fee_pct.positive? ? "pct" : "none",
                              fee: s.booking_card_fee_pct) if s.booking_card_on),
        (Payments::Option.new(key: "paynow", label: "PayNow", icon: Payments::ICONS["paynow"], fee_kind: "none", fee: 0.to_d) if s.booking_paynow_on) ].compact
    end

    def short_notice?(first_day, today = Date.current) = first_day.present? && first_day - SHORT_NOTICE_DAYS < today

    def money(amount) = "S$#{format('%.2f', amount.to_d)}"

    # One Personal account per company taking personal bookings, and per company with a booking the person added by its
    # Booking ID; the person's Individual clients read in one query.
    def personal(app_account)
      added = ActsAsTenant.without_tenant { AppBookingLink.where(app_account_id: app_account.id).select(:company_id) }
      companies = Company.active.where(accepts_personal_bookings: true).or(Company.active.where(id: added)).order(:name).to_a
      clients = ActsAsTenant.without_tenant do
        Client.kept.individual.where(app_account_id: app_account.id, company_id: companies.map(&:id)).index_by(&:company_id)
      end
      companies.map do |company|
        client = clients[company.id]
        Account.new(key: "personal-#{company.id}", kind: "personal", company:, client_user: nil, client:, app_account:,
                    can_book: company.accepts_personal_bookings)
      end
    end

    # A school / company link the person may book with: the client user is kept, accepted by this person, has a booking role,
    # and its matched work email is on the account and verified within 12 months (else paused). The company (active) and
    # client (kept) are checked where the account is built (links) or by the caller (booking alerts).
    def link_live?(user, app_account, today = Date.current, identities: nil)
      return false unless user.kept? && user.app_link_status == "accepted" && user.app_account_id == app_account.id && ClientUserAccess::BOOK.include?(user.role)

      identity = identities ? identities[user.app_matched_email] : app_account.identities.find { it.email? && it.work? && it.value == user.app_matched_email }
      identity.present? && !identity.links_paused?(today)
    end

    def links(app_account, today)
      identities = app_account.identities.select { it.email? && it.work? }.index_by(&:value)
      users = ActsAsTenant.without_tenant do
        ClientUser.kept.where(app_account_id: app_account.id, app_link_status: "accepted", role: ClientUserAccess::BOOK).to_a
      end
      users = users.select { link_live?(it, app_account, today, identities:) }
      companies = Company.active.where(id: users.map(&:company_id).uniq).index_by(&:id)
      clients = ActsAsTenant.without_tenant { Client.kept.where(id: users.map(&:client_id)).index_by(&:id) }
      users.filter_map do |user|
        company = companies[user.company_id] or next
        client = clients[user.client_id] or next
        Account.new(key: "link-#{user.id}", kind: "link", company:, client_user: user, client:, app_account:, can_book: true)
      end.sort_by { [ it.client.name.downcase, it.tc.downcase ] }
    end
  end
end
