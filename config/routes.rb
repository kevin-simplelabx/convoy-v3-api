Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  # Staff Access: the page a client's contact opens from the confirmation email (HTML rendered by the API, no sign-in)
  get "domain_confirmations/:token", to: "domain_confirmations#show", as: :domain_confirmation
  post "domain_confirmations/:token", to: "domain_confirmations#answer"

  devise_for :users, skip: :all
  devise_for :portal_accounts, skip: :all
  devise_for :driver_accounts, skip: :all
  devise_for :app_accounts, skip: :all

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      resource :session, only: %i[show create update destroy]
      resource :cable_ticket, only: :create # Convoy OS WebSocket (WorkspaceChannel)
      # Convoy OS Forgot Password (E8)
      post "password/forgot", to: "passwords#forgot", as: :forgot_password
      post "password/reset", to: "passwords#reset", as: :reset_password

      # Client Portal sign-in (people at Managed Clients)
      namespace :portal do
        resource :session, only: %i[show create update destroy] do
          post :lookup
          post :code
          post :verify
        end
        resource :password, only: :create
        resource :me, only: :show, controller: :me
        resources :roles, only: :index
        resources :users, only: %i[index create update destroy]
        resources :teams, only: %i[index create update destroy]
        resources :bookings, only: %i[index show create] do
          collection do
            get :form
            post :estimate
          end
          member do
            post :approve
            post :decline
            get :cancel, action: :cancel_options
            post :cancel
          end
        end
        resources :approvals, only: :index
        get :home, to: "pages#home"
        get :shuttles, to: "pages#shuttles"
        get :notices, to: "pages#notices"
        get :invoices, to: "pages#invoices"
        get :map, to: "map#show"
        get "map/runs/:id", to: "map#run", as: :map_run
        get "map/students", to: "map#students", as: :map_students
        patch "booking_trips/:id/accept_changes", to: "bookings#accept_changes", as: :accept_changes_booking_trip
        resources :end_customers, only: :create
        resources :approval_flows, only: %i[index update], param: :for do
          post :try, on: :collection, action: :try_booking
          member do
            patch :otherwise
            post "rules", action: :create_rule, as: :rules
            patch "rules/:id", action: :update_rule, as: :rule
            delete "rules/:id", action: :destroy_rule
            post "rules/:id/move", action: :move_rule, as: :move_rule
          end
        end
        scope :settings, controller: :settings, as: :settings do
          get :sites
          patch :brand
          get :billing
          patch "billing/organisation", action: :organisation_billing, as: :organisation_billing
          patch "billing/sites/:id", action: :site_billing, as: :site_billing
        end
      end

      # Convoy Driver app (drivers' phones)
      namespace :driver_app, path: "driver" do
        resource :cable_ticket, only: :create
        resource :device, only: %i[update destroy]
        resource :session, only: %i[show create update destroy] do
          post :code
          post :email
          post :new_device
          post "new_device/code", action: :new_device_code, as: :new_device_code
          post :challenge
          post :biometric
        end
        # Account Security › Logged-in Devices
        get "sessions", to: "logged_in_devices#index", as: :sessions
        delete "sessions/others", to: "logged_in_devices#destroy_others", as: :other_sessions
        resource :password, only: :update do
          post :code
          post :verify
          post :reset
        end
        resource :mobile, only: :update, controller: :mobile do
          post :code
          post :number
          post :resend
        end
        resource :account, only: %i[update destroy], controller: :account do
          post :code
        end
        resource :biometric, only: %i[update destroy], controller: :biometric do
          post :code
        end
        resources :companies, only: :index, param: :key do
          member do
            post :accept
            post :decline
            post :disconnect
          end
        end
        get "companies/:key", to: "companies#show", as: :company_profile
        resource :company, only: :show, controller: :company
        resource :profile, only: %i[show update] do
          patch :email
          post "email/code", action: :email_code, as: :email_code
          post "email/verify", action: :email_verify, as: :email_verify
        end
        resources :licences, only: %i[create update destroy] do
          post :capture, on: :collection
        end
        resource :vehicle, only: :show, controller: :vehicle do
          get :history
          resources :handovers, only: :create, controller: :vehicle_handovers do
            resources :photos, only: :update, controller: :vehicle_handover_photos
          end
        end
        resources :runs, only: %i[index show] do
          collection do
            get :schedule
            get :on_going
          end
          member do
            post :seen
            post :start
            post :arrive
            post :leave
            post :skip_stop
            post :attendance
            post :scan
            post :count
            post :complete
            post :force_end
            post :skip
            post :app_choice
            post :standby_arrive
            post :standby_leave
            post :standby_skip
            # V8-R1: one set of actions for every leg before / after the stops ({ leg, client_id, at }; leg_board { boarded })
            post :leg_arrive
            post :leg_leave
            post :leg_skip
            post :leg_board
            patch :route
            post :geofence
            post :disposal_start
            post :disposal_run_start
            post :disposal_run_end
            post :disposal_extend
            post :disposal_end
            post "dry/briefed", action: :dry_briefed, as: :dry_briefed
            post "dry/photos", action: :dry_photo, as: :dry_photo
            put "dry/stops/:stop_id", action: :dry_stop, as: :dry_stop
            post "dry/done", action: :dry_done, as: :dry_done
          end
        end
        resources :positions, only: :create
        resource :shift, only: :update
        resource :status, only: :create
        resources :shifts, only: :index
        resources :notifications, only: :index do
          post :read, on: :member
          post :read_all, on: :collection
        end
        resources :notices, only: :show do
          post :acknowledge, on: :member
        end
        # Got It on a route change (V9-D1)
        resources :route_changes, only: [] do
          post :seen, on: :member
        end
        resource :config, only: :show, controller: :config
        resource :earnings, only: :show
      end
      resources :companies, only: %i[index show create update]

      # Convoy App (parents, shuttle staff, people who book buses)
      namespace :convoy_app, path: "app" do
        resource :cable_ticket, only: :create
        # Child mode (Child Login): child session token only
        namespace :child do
          resource :session, only: %i[create show]
          get :pass_key, to: "sessions#pass_key"
          resource :cable_ticket, only: :create
          resource :home, only: :show, controller: :home
          resource :live, only: :show, controller: :live
          resource :skip_request, only: :create
          resources :stops, only: :index
          resource :account, only: %i[show update]
          resource :push_token, only: %i[update destroy]
          resources :notifications, only: :index do
            post :read_all, on: :collection
          end
        end
        resource :session, only: %i[show create destroy] do
          post :code
          post :email
          post "work/code", action: :work_code, as: :work_code
          post :work
          post :new_device
          post "new_device/code", action: :new_device_code, as: :new_device_code
          post :challenge
          post :biometric
        end
        # Create Account (steps 1–2)
        resource :signup, only: :create do
          post :code
        end
        resource :password, only: :update do
          post :code
          post :verify
          post :reset
        end
        resource :biometric, only: %i[update destroy], controller: :biometric do
          post :code
        end
        resource :profile, only: %i[show update destroy]
        resources :identities, only: %i[index destroy] do
          collection do
            post :code
            post :verify
            post "confirm/code", action: :confirm_code, as: :confirm_code
            post :confirm
          end
        end
        resource :device, only: %i[update destroy]
        get :home, to: "home#show"
        post "home/banners/:id/dismiss", to: "home#dismiss", as: :home_banner_dismiss
        get :activity, to: "home#activity"
        get :alerts, to: "alerts#index"
        post "alerts/read_all", to: "alerts#read_all", as: :alerts_read_all
        post "alerts/:id/read", to: "alerts#read", as: :alert_read, constraints: { id: /\d+/ }
        get :organisations, to: "organisations#index"
        post "organisations/:kind/:id/accept", to: "organisations#accept", as: :accept_organisation, constraints: { kind: /shuttle|bookings/ }
        post "organisations/:kind/:id/decline", to: "organisations#decline", as: :decline_organisation, constraints: { kind: /shuttle|bookings/ }
        # Shuttles (staff rider): :employer_id is the id of an employer in GET /app/shuttles
        get "shuttles", to: "shuttles#index"
        get "shuttles/alerts", to: "shuttle_alerts#index", as: :shuttle_alerts
        put "shuttles/pause", to: "shuttle_alerts#pause", as: :shuttle_pause
        delete "shuttles/pause", to: "shuttle_alerts#resume"
        scope "shuttles/:employer_id", constraints: { employer_id: /\d+/ }, as: :shuttle_employer do
          resource :usual, only: %i[show update destroy], controller: "shuttle_usuals"
          get "routes/:id", to: "shuttle_routes#show", as: :route
          get "routes/:id/schedule", to: "shuttle_routes#schedule", as: :route_schedule
          put "routes/:id/pin", to: "shuttle_routes#pin", as: :route_pin
          put "routes/:id/stops/:stop_id/bell", to: "shuttle_routes#bell", as: :route_stop_bell
          get "routes/:id/alerts", to: "shuttle_alerts#show", as: :route_alerts
          put "routes/:id/alerts", to: "shuttle_alerts#update"
        end
        resources :company_suggestions, only: :create
        resources :access_requests, only: :create
        resources :schools, only: :index
        resource :household, only: %i[show create destroy] do
          get :postal
          get :options
          post :invite_link, to: "household_invites#link"
          post "invites/check", to: "household_invites#check"
          post :invites, to: "household_invites#create"
          get :guardians, to: "household_guardians#index"
          put "dependants/:dependant_id/guardians/:member_id", to: "household_guardians#update", as: :dependant_guardian
          # Child Login (parent side)
          get "dependants/:dependant_id/child_login", to: "household_child_logins#show", as: :child_login
          delete "dependants/:dependant_id/child_login", to: "household_child_logins#destroy"
          post "dependants/:dependant_id/child_login/code", to: "household_child_logins#code", as: :child_login_code
          delete "dependants/:dependant_id/child_login/code", to: "household_child_logins#cancel_code"
          resources :dependants, only: %i[create update], controller: "household_dependants"
          resources :members, only: :update, controller: "household_members" do
            member do
              post :approve
              post :decline
            end
          end
          resources :invitations, only: :index, controller: "household_invitations" do
            member do
              post :accept
              post :decline
            end
          end
          resources :links, only: :show, param: :token, controller: "household_links", constraints: { token: %r{[^/]+} } do
            post :join, on: :member
          end
        end
        resource :school, only: :show, controller: "school" do
          get "riders/:dependant_id/bus", action: :bus, as: :rider_bus
          get :live
          get :apply, to: "school_applications#new"
          post "apply/review", to: "school_applications#review", as: :apply_review
          post :apply, to: "school_applications#create"
          resources :requests, only: :show, controller: "school_requests" do
            member do
              post :withdraw
              post :agree
            end
          end
          get :changes, to: "school_changes#index"
          post :renewals, to: "school_changes#renew"
          post :service_changes, to: "school_changes#change"
          post :stops, to: "school_changes#stop"
          get :address_change, to: "school_address_changes#show"
          post "address_change/review", to: "school_address_changes#review", as: :address_change_review
          post :address_change, to: "school_address_changes#create"
          # Phase 4b: Bus Not Required, School Calendar, Contact + Report an Issue, Stop Photos
          resources :absences, only: %i[index create destroy], controller: "school_absences"
          get :calendar
          get :contact, to: "school_contact#show"
          post :issues, to: "school_contact#create"
          resources :stop_photos, only: :index, controller: "school_stop_photos" do
            post :photos, on: :member, action: :create
          end
        end
        # Bookings: ?account= is a key from GET /app/bookings/accounts ("personal-<company_id>", "link-<client_user_id>")
        get "bookings/accounts", to: "bookings#accounts", as: :booking_accounts
        get "bookings/form", to: "bookings#form", as: :booking_page
        post "bookings/estimate", to: "bookings#estimate", as: :booking_estimate
        get "bookings/points", to: "booking_points#index", as: :booking_points
        post "bookings/points", to: "booking_points#create"
        # Add a Booking by its Booking ID (V8-B3)
        get "bookings/link/preview", to: "booking_links#preview", as: :booking_link_preview
        post "bookings/link", to: "booking_links#create", as: :booking_link
        resources :bookings, only: %i[index show create], constraints: { id: /\d+/ } do
          member do
            post :accept_changes, to: "booking_actions#accept_changes"
            post :reply, to: "booking_actions#reply"
            get :cancel, to: "booking_actions#cancel_options"
            post :cancel, to: "booking_actions#cancel"
            get :copy, to: "booking_actions#copy"
            get :track, to: "booking_actions#track"
          end
        end
        get :fees, to: "fees#index"
        get "fees/invoices/:id", to: "fees#show", as: :fee_invoice
        post "fees/invoices/:id/pay", to: "fees#pay", as: :fee_invoice_pay
        get :cca, to: "cca#show"
        post "cca/quote", to: "cca#quote", as: :cca_quote
        post "cca/payments", to: "cca#create", as: :cca_payments
        put "cca/same_days", to: "cca#same_days", as: :cca_same_days
        patch "cca/bookings/:id/not_riding", to: "cca#not_riding", as: :cca_booking_not_riding
      end

      # Convoy Admin
      resources :message_terms, only: %i[index create update destroy]
      # V8-C4: the built-in MOE School Calendar's days and terms (every company reads them)
      scope "admin/calendars/moe", as: :admin_moe_calendar do
        resources :days, controller: :moe_calendar_days, only: %i[index create update destroy]
      end
      resources :regions, only: %i[index update], param: :code
      # Convoy Admin > Sign-ups > Drivers (V5-A4)
      resources :driver_accounts, only: %i[index show update destroy] do
        member do
          post :suspend
          post :lift
        end
      end
      resources :app_releases, only: %i[index create update destroy]
      resources :partner_apps, only: %i[index create update destroy]
      get "leads", to: "company_leads#index"
      resources :staff_access_requests, only: :index do
        member do
          patch :approve
          patch :decline
        end
      end
      patch "leads/:id", to: "company_leads#update", as: :lead, constraints: { id: %r{[^/]+} }
      resources :school_checks, only: %i[index update]
      resources :directory_schools, only: :index
      scope "discover", controller: :discover, as: :discover do
        get :advertisers
        post :advertisers, action: :create_advertiser
        patch "advertisers/:id", action: :update_advertiser, as: :advertiser
        delete "advertisers/:id", action: :destroy_advertiser
        get :placements
        post :placements, action: :create_placement
        get "placements/:id", action: :placement, as: :placement
        patch "placements/:id", action: :update_placement
        delete "placements/:id", action: :destroy_placement
        post "placements/:id/pause", action: :pause, as: :placement_pause
        post "placements/:id/resume", action: :resume, as: :placement_resume
        post "placements/:id/end", action: :end_now, as: :placement_end
        post "placements/:id/duplicate", action: :duplicate, as: :placement_duplicate
      end

      # Dashboard
      get "dashboard", to: "dashboard#show"
      get "dashboard/widgets", to: "dashboard#widgets"
      get "dashboard/layout", to: "dashboard#layout"
      put "dashboard/layout", to: "dashboard#save_layout"
      patch "dashboard/layout", to: "dashboard#update_layout"
      delete "dashboard/layout", to: "dashboard#reset_layout"
      get "dashboard/roles", to: "dashboard#roles"
      get "dashboard/roles/:role", to: "dashboard#role", as: :dashboard_role
      put "dashboard/roles/:role", to: "dashboard#save_role", as: nil
      delete "dashboard/roles/:role", to: "dashboard#reset_role", as: nil

      # School Bus
      resources :schools, only: %i[index show create destroy] do
        get :setup_defaults, on: :collection, to: "school_setup_wizards#defaults"
        post :wizard, on: :collection, to: "school_setup_wizards#create"
        resource :wizard, controller: :school_setup_wizards, only: %i[show update] do
          put "steps/:number", action: :step, as: :step
        end
        put :route_labels, on: :member, action: :update_labels
        post :unlock, on: :member
        get :setup, on: :member
        resource :levels, controller: :school_levels, only: %i[show update]
        resource :bus_attendants, controller: :school_attendant_policies, only: %i[show update]
        resource :bus_bay, controller: :school_bus_bays, only: %i[show update] do
          resources :photos, controller: :school_bus_bay_photos, only: %i[create destroy]
        end
        resource :policy, controller: :school_policies, only: %i[show create]
        resource :payment_methods, controller: :school_payment_methods, only: %i[show update]
        resource :operator_pay, controller: :school_operator_pays, only: %i[show update] do
          post :calculator
        end
        resources :stops, controller: :school_stops, only: %i[index update destroy] do
          post :import, on: :collection
        end
        get :stop_assignment, to: "school_stops#assignment"
        post :routing_runs, to: "routing#run"
        get :route_charges, to: "route_money#charges"
        get :routes, to: "school_plans#running_routes"
        resource :cca_rides, only: %i[show update] do
          post :not_running
        end
        resources :bills, controller: :school_bills, only: :index do
          collection do
            get :export
            get :differences
            post :pay, action: :pay_many
          end
        end
        get :bill_runs, to: "school_bills#runs"
        get :documents, to: "school_documents#index"
        resources :payouts, controller: :school_payouts, param: :operator_id, only: %i[index update] do
          member do
            post :lines, action: :add_line
            delete "lines/:line_id", action: :remove_line, as: :line
            post :send, action: :send_to_finance, as: :send_to_finance
            post :recall
            post :send_back
            post :approve
            post :reopen
            post :payments, action: :pay
          end
        end
        get :statement, to: "school_documents#statement"
        get :live, to: "school_live#index"
        get "live/runs/:id", to: "school_live#run", as: :live_run
        get :dashboard, to: "school_dashboard#show"
        get "dashboard/finance", to: "school_dashboard#finance", as: :dashboard_finance
        post :bill_runs, to: "school_bills#draft"
        post "bill_runs/issue", to: "school_bills#issue", as: :issue_bill_runs
        resources :bus_requests, only: %i[index create] do
          collection do
            post :accept, action: :accept_many
            post :decide
            post :message
          end
        end
        resources :families, only: %i[index create], shallow: true do
          collection do
            post :import
            get :export
          end
        end
        resources :rider_assignments, only: :create do
          collection do
            post :remove
            post :move
            post :notify
          end
        end
        resources :plans, controller: :school_plans, only: %i[index create], shallow: true
        post :rider_links, to: "school_stops#link"
        post "rider_links/remove", to: "school_stops#unlink", as: :remove_rider_links
        resources :rider_datasets, only: %i[index create destroy] do
          post :preview, on: :collection
        end
        get :rider_events, to: "rider_datasets#events"
        resources :riders, controller: :school_riders, only: %i[index create update destroy], param: :rid do
          get :export, on: :collection
        end
        resources :academic_years, only: %i[index create], shallow: true
      end
      get "routing/settings", to: "routing#settings"
      put "routing/settings", to: "routing#save_settings"
      get "routing_runs/:id", to: "routing#show_run", as: :routing_run
      patch "school_bills/settings", to: "school_bills#settings", as: :school_bill_settings
      get "school_payouts/:id/voucher", to: "school_payouts#voucher", as: :school_payout_voucher
      resources :school_documents, only: :show do
        post :void, on: :member
      end
      resources :school_bills, only: :show do
        member do
          post :payments, action: :pay
          post :waive_late
          post :notes, action: :add_note
        end
      end
      resources :bus_requests, only: :show do
        collection do
          get :alerts
          get :digest
        end
        member do
          get :move_check
          post :open
          post :acknowledge
          post :move_answer
          post :accept
          post :reoffer
          post :record_payment
          post :confirm_change
          post :confirm_stop
          post :not_agreed
          post :end_rider
          post :tell_now
        end
      end
      resources :families, only: %i[show update destroy] do
        member do
          post :guardians, action: :guardian
          match "guardians/:guardian_id", action: :guardian, via: %i[patch delete], as: :guardian
          post :riders, action: :link
          delete "riders/:rid", action: :unlink, as: :rider
          get :candidates
        end
      end
      resources :feasibility_studies, only: %i[index show create update destroy] do
        get :fare_source, on: :collection
        member do
          match :rows, via: %i[post delete]
          delete "rows/:row_id", action: :destroy_row, as: :row
          post :copy
          post :geocode
          post :scenarios, action: :add_scenario
        end
      end
      resources :feasibility_scenarios, controller: :feasibility_studies, only: [] do
        member do
          patch "/", action: :update_scenario, as: ""
          delete "/", action: :destroy_scenario
          post :run
          post :use_suggested_fares, action: :use_suggested
        end
      end
      patch "route_charges/:id", to: "route_money#update_charge", as: :route_charge
      delete "route_charges/:id", to: "route_money#remove_charge"
      delete "route_replacements/:id", to: "route_money#remove_replacement", as: :route_replacement
      resources :routes, controller: :school_routes, only: %i[update destroy] do
        member do
          put :stops, action: :update_stops
          post :reset
          post :optimise
          post :vehicle, to: "route_money#vehicle"
          post :prices, to: "route_money#price"
          patch :pay_setup, to: "route_money#pay_setup"
          get :replacements, to: "route_money#replacements"
          post :replacements, to: "route_money#add_replacement"
          post :charges, to: "route_money#add_charge"
        end
        delete "prices/:price_id", to: "route_money#remove_price", as: :price
        delete "vehicle_changes/:change_id", to: "route_money#remove_vehicle", as: :vehicle_change
      end
      resources :plans, controller: :school_plans, only: %i[show update destroy] do
        resources :routes, controller: :school_routes, only: :create
        post :route_again, to: "school_routes#route_again"
        post :optimise, to: "school_routes#optimise_all"
        post :reset, to: "school_routes#reset_all"
        member do
          post :comments, action: :comment
          delete "comments/:comment_id", action: :uncomment, as: :comment
          get :compare
          get :estimate
          post :adopt
          post :cancel_adoption
          post :undo # V8-F1 { step }
          post :redo
        end
      end
      resources :stop_photo_requests, only: %i[index create destroy] do
        member do
          post :close
          post :reopen
          post :submissions, action: :receive
        end
        collection do
          put :auto
          post "submissions/:id/accept", action: :accept, as: :accept_submission
          post "submissions/:id/reject", action: :reject, as: :reject_submission
        end
      end
      resources :stops, only: %i[index show create update destroy] do
        collection do
          get :nearby
          get :requests
        end
        member do
          post :library, action: :ask_library
          post :review
          match "points/:point_id/photo", action: :photo, via: %i[post delete], as: :point_photo
        end
      end
      resources :map_zones, only: :index
      resources :academic_years, only: %i[show destroy] do
        resource :fares, controller: :fare_tables, only: %i[show update] do
          get :copy
          post :preview
        end
        resources :extra_charges, only: %i[index create update destroy] do
          post :end, on: :member, action: :end_charge
          post :preview, on: :collection
        end
        resources :sessions, controller: :bus_sessions, only: :index do
          collection do
            put "/", action: :update
            get :copy
          end
        end
        resource :registration, controller: :school_registrations, only: %i[show update] do
          post :schedule
          post :unschedule
          post :release
        end
        member do
          put :calendar, action: :update_calendar
          put :holidays, action: :update_holidays
          get :public_holidays
          get :setup
          post :unlock
        end
      end

      # Ops Control (shown as Ops Overview; the path stays)
      scope "ops_control", controller: :ops_control, as: :ops_control do
        get "/", action: :index
        get "log", action: :log
        get "runs/:id", action: :run, as: :run
        post "runs/:id/acknowledge", action: :acknowledge, as: :acknowledge
      end

      # Live Ops (V5-D1): views per client as tabs; the drawer's key is a run's Scheduler key (has "|")
      resources :live_views, only: %i[index show create update destroy] do
        collection do
          put :prefs
          get :clients
        end
        member do
          get :board
          get "runs/:key", action: :run, as: :run, constraints: { key: %r{[^/]+} }
        end
      end

      # Onboarding (new company: menu tour + Get Started checklist)
      scope "onboarding", controller: :onboarding, as: :onboarding do
        get "/", action: :show
        post "tour_done", action: :tour_done
        post "hide", action: :hide
        post "show", action: :reveal, as: :reveal
        post "pay_samples", action: :pay_samples
      end

      # Live Map
      # Plan (Trips > Plan, code name FleetPlan; controllers fleet_plan_*, no FleetPlan namespace: the service module has that name)
      scope "fleet_plan", as: :fleet_plan do
        resource :settings, controller: :fleet_plan_settings, only: %i[show update]
        get "board", to: "fleet_plan_boards#show", as: :board
        get "board/fit", to: "fleet_plan_boards#fit", as: :board_fit
        get "vehicles/:id/goals", to: "fleet_plan_vehicle_goals#show", as: :vehicle_goals
        patch "vehicles/:id/goals", to: "fleet_plan_vehicle_goals#update"
        # Drafts and approvals (V4-F3). Item keys look like trip:12:run:0:slot:1 / route:5.
        resources :drafts, controller: :fleet_plan_drafts, only: %i[index show create update destroy] do
          member do
            patch "items/:key", action: :move, as: :move_item, constraints: { key: %r{[^/]+} }
            patch "drivers/:vehicle_id", action: :driver, as: :driver
            get :live_changes
            post "live_changes/:key", action: :review, as: :review, constraints: { key: %r{[^/]+} }
            get :compare
            post :apply
          end
        end
        # Version History and the manual bus order (V4-F4)
        resources :versions, controller: :fleet_plan_versions, only: %i[index show create] do
          get :compare, on: :member
        end
        patch "order", to: "fleet_plan_vehicle_goals#order", as: :order
        # V5-C2: Unconfirmed Trips (board key "p|<id>"); Convert to Trip = trip_form, then POST /trips { fleet_plan_unconfirmed_trip_id }
        resources :unconfirmed_trips, controller: :fleet_plan_unconfirmed_trips, only: %i[index show create update destroy] do
          get :trip_form, on: :member
        end
        resources :requests, controller: :fleet_plan_requests, only: :index do
          member do
            post :approve
            post :decline
          end
        end
      end

      get "geo/postal/:code", to: "geo#postal", as: :geo_postal
      get "geo/search", to: "geo#search", as: :geo_search
      get "geo/reverse", to: "geo#reverse", as: :geo_reverse
      post "roads/estimate", to: "roads#estimate", as: :roads_estimate # V8-C3
      scope "live_map", controller: :live_map, as: :live_map do
        get "/", action: :index
        get "vehicles/:id", action: :vehicle, as: :vehicle
        get "vehicles/:id/runs", action: :runs, as: :vehicle_runs
        get "runs/:id/track", action: :track, as: :run_track
      end

      # Reports
      scope "reports", controller: :reports, as: :reports do
        get "shuttle/options", action: :options, as: :shuttle_options
        get "shuttle", action: :shuttle
        get "shuttle/grid", action: :grid, as: :shuttle_grid
      end

      # Finance
      scope "finance", as: "finance" do
        resource :settings, controller: :finance_settings, only: %i[show update] do
          post :lock
          post :unlock
          patch :invoicing
        end
        # Invoice Log (V3 F3): what Manual invoicing queues for finance to make in their own software.
        get "invoice_log", to: "invoice_log#index", as: :invoice_log
        get "invoice_log/summary", to: "invoice_log#summary", as: :invoice_log_summary
        post "invoice_log/:id/done", to: "invoice_log#done", as: :invoice_log_done
        post "invoice_log/:id/undo", to: "invoice_log#undo", as: :invoice_log_undo
        resources :invoices, controller: :client_invoices do
          collection do
            get :ready
            get :ad_hoc
            get :summary
            get :clients
            get :statement
          end
          member do
            post :issue
            post :void
            post :payments, action: :pay
            post :credit_note, action: :credit
            post :send, action: :send_invoice
          end
        end
        scope "operator_pay", controller: :operator_payments, as: :operator_pay do
          get :requests
          put :costs, action: :set_cost
          post :items, action: :create_item
          delete "items/:id", action: :destroy_item, as: :item
          post :approve
          post :ad_hoc
          get :batches
          get "batches/:id", action: :batch, as: :batch
          patch "batches/:id", action: :update_batch
          delete "batches/:id", action: :cancel_batch
          delete "batches/:id/operators/:batch_operator_id", action: :remove_operator, as: :batch_operator
          post "batches/:id/payments", action: :pay, as: :batch_payments
          post "batches/:id/mark_paid", action: :mark_paid, as: :batch_mark_paid
          post "batches/:id/bank_file", action: :bank_file, as: :batch_bank_file
          get "batches/:id/bank_file.csv", action: :download_bank_file, as: :batch_bank_file_csv, format: false, defaults: { format: :csv }
        end
        get "vehicles/pl", to: "vehicle_pl#fleet", as: :vehicles_pl
        get "vehicles/spikes", to: "vehicle_pl#spikes", as: :vehicles_spikes
        post "vehicles/spikes/ack", to: "vehicle_pl#ack_spike", as: :vehicles_spikes_ack
        get "vehicles/due", to: "vehicle_pl#due", as: :vehicles_due
        get "vehicles/:vehicle_id/pl", to: "vehicle_pl#vehicle", as: :vehicle_pl
        post "vehicles/:vehicle_id/entries", to: "vehicle_pl#create_entry", as: :vehicle_entries
        patch "vehicles/:vehicle_id/entries/:id", to: "vehicle_pl#update_entry", as: :vehicle_entry
        delete "vehicles/:vehicle_id/entries/:id", to: "vehicle_pl#destroy_entry"
        get "vehicles", to: "vehicle_financials#index"
        get "vehicles/:vehicle_id", to: "vehicle_financials#show", as: :vehicle
        patch "vehicles/:vehicle_id", to: "vehicle_financials#update"
        post "vehicles/:vehicle_id/instalments", to: "vehicle_financials#instalments", as: :vehicle_instalments
        get "documents", to: "finance_documents#index"
        get "school_collections", to: "finance_school_collections#index"
        get "documents/brand", to: "finance_documents#brand_info", as: :documents_brand
        get "documents/payment_notices/:id", to: "finance_documents#payment_notice", as: :payment_notice
        get "billing/:client_id", to: "client_billing#show", as: :billing
        patch "billing/:client_id", to: "client_billing#update"
      end

      # HR (driver pay)
      scope "pay", as: "pay" do
        resources :rate_plans, controller: :pay_rate_plans do
          post :sample, on: :collection
          post :check, on: :collection
          member do
            post "overlaps/check", action: :check_overlap, as: :check_overlap
            post :lock
            post :unlock
            get :coverage
          end
        end
        resources :schemes, controller: :pay_schemes do
          post :sample, on: :collection
          member do
            post :lock
            post :unlock
          end
        end
        get "earnings", to: "pay_earnings#index"
        patch "earnings/visibility", to: "pay_earnings#visibility", as: :earnings_visibility
        get "earnings/:driver_id", to: "pay_earnings#show", as: :earning
        post "earnings/:driver_id/confirm", to: "pay_earnings#confirm", as: :earning_confirm
        delete "earnings/:driver_id/confirm", to: "pay_earnings#reopen"
        post "simulate", to: "pay_simulator#simulate"
        get "simulate/sample", to: "pay_simulator#sample", as: :simulate_sample
        get "simulator_templates", to: "pay_simulator#templates"
        put "simulator_templates/:slot", to: "pay_simulator#save_template", as: :simulator_template
        delete "simulator_templates/:slot", to: "pay_simulator#delete_template"
        resources :bonuses, controller: :pay_bonuses do
          get :periods, on: :collection
          member do
            post :lock
            post :unlock
          end
        end
        get "audit_log", to: "pay_audit_log#index"
        resources :rewards, controller: :pay_rewards
        get "points", to: "pay_points#index"
        get "points/:driver_id", to: "pay_points#show", as: :points_driver
        post "points/:driver_id", to: "pay_points#create"
        resources :drivers, controller: :pay_drivers, only: %i[index show] do
          member do
            post ":kind", action: :create_assignment, as: :assignments, constraints: { kind: /schemes/ }
            patch ":kind/:assignment_id", action: :update_assignment, as: :assignment, constraints: { kind: /schemes/ }
            delete ":kind/:assignment_id", action: :destroy_assignment, constraints: { kind: /schemes/ }
            post "rate_overrides", action: :create_override, as: :rate_overrides
            patch "rate_overrides/:override_id", action: :update_override, as: :rate_override
            delete "rate_overrides/:override_id", action: :destroy_override
            post "rate_overrides/:override_id/end_now", action: :end_override, as: :end_rate_override
          end
        end
      end

      # Settings
      resource :profile, only: %i[show update]
      resources :countries, only: :index
      resources :country_requests, only: %i[index create] do
        member do
          post :withdraw
          post :approve
          post :decline
        end
      end
      resources :users, only: %i[index show create update destroy] do
        get :roles, on: :collection
        member do
          post :suspend
          post :activate
        end
      end
      get "downloads/:token", to: "downloads#show", as: :download
      resources :document_reads, only: %i[create show] do
        post :cancel, on: :member # V8-E2 Stop
      end

      # Calendars
      resources :public_holidays, only: %i[index create update destroy] do
        post :import, on: :collection
      end
      resources :calendars do
        get :trips, on: :member
        resources :days, controller: :calendar_days, only: %i[create update destroy]
      end

      # Clients
      get "client_users/roles", to: "client_users#roles", as: :client_user_roles
      resources :access_requests, only: :index # Convoy App Request Access asks routed to this company (no HTML screen yet)
      resources :clients do
        put :bookable_vehicle_types, on: :member
        resource :cancellation_policy, controller: :client_cancellation_policies, only: %i[show update]
        resources :users, controller: :client_users, only: %i[index create update destroy]
        resources :riders, controller: :client_riders, only: %i[index destroy]
        resources :email_domains, controller: :client_email_domains, only: %i[index create destroy] do
          post :resend, on: :member
        end
        resources :sites, controller: :client_sites, only: %i[index create update destroy]
        resources :end_customers, controller: :client_end_customers, only: %i[index create update destroy] do
          post :add_as_client, on: :member
        end
        resources :contacts, controller: :client_contacts, only: %i[index create update destroy]
        resources :pickup_points, controller: :client_pickup_points, only: %i[index create update destroy]
      end

      # Fleet
      resources :vehicle_types, only: %i[index create update destroy] do
        patch :toggle, on: :member
      end
      resources :vehicle_type_requests, only: %i[index create] do
        member do
          patch :approve
          patch :decline
        end
      end
      resources :vehicle_teams, only: %i[index create update destroy] do
        put :bulk, on: :collection
      end
      resources :operators
      resources :banks, only: :index do
        get :branch, on: :member
      end
      resources :vehicles do
        post :external, on: :collection, action: :create_external
        resources :driver_schedules, controller: :vehicle_driver_schedules, only: %i[index create destroy]
        resources :log_cards, controller: :vehicle_log_cards, only: %i[index create destroy] do
          patch :resolve_plate, on: :member
        end
        resources :insurance_policies, controller: :vehicle_insurance_policies, only: %i[index create update destroy] do
          post :renew, on: :collection
        end
        resources :insurance_documents, controller: :vehicle_insurance_documents, only: %i[create update destroy]
        resources :depots, controller: :vehicle_depots, only: %i[index create]
      end
      concern :invited do
        member do
          patch :resend
          patch :accept
          patch :decline
          patch :reinvite
          patch :remove
          get :details
          patch :display, action: :set_display
        end
      end
      resources :drivers, concerns: :invited do
        resources :parkings, controller: :driver_parkings, only: %i[index create]
        resources :shifts, controller: :driver_shifts, only: :index
      end
      resources :operator_drivers, concerns: :invited do
        get :assign_preview, on: :collection
        patch :assign_vehicle, on: :member
      end
      # Bus Attendants + Managed Bus Attendants (?kind=); files nric | licence | other, a 5-minute link per file (V8-D1)
      resources :attendants, only: %i[index show create update destroy] do
        member do
          post :files, action: :add_file
          delete "files/:file_id", action: :remove_file, as: :file
          post "files/:file_id/link", action: :file_link, as: :file_link
        end
      end

      # Fuel & Energy
      # new: the blank form (API mode leaves :new out of resources unless named)
      resources :fuel_entries, only: %i[index new show create update destroy] do
        get :vehicles, on: :collection
      end
      resources :fuel_companies, only: :index do
        put :bulk, on: :collection
      end
      resources :fuel_alerts, only: :index do
        member do
          patch :check
          patch :reopen
        end
      end
      get "fuel/kpis", to: "fuel#kpis", as: :fuel_kpis
      get "fuel/usage", to: "fuel#usage", as: :fuel_usage
      resource :external_share_link, only: :show do
        post :reset
      end
      resources :external_vehicle_submissions, only: :index do
        patch :dismiss, on: :member
      end

      # Trip form drafts (V5-F3)
      resources :trip_drafts, only: %i[index show update destroy]

      # Trips
      resources :trips do
        get :next_number, on: :collection
        get :prices, on: :member
        # The Changes box of Edit Trip (V9-C2)
        post :changes_preview, on: :member
        # Create Dry Run (V4-D1): a one-off Dry Run trip copied from this trip
        post :dry_run, on: :member
        resources :attachments, controller: :trip_attachments, only: %i[create destroy]
        resources :assignments, controller: :trip_assignments, only: %i[index create destroy]
        resources :run_groups, controller: :trip_run_groups, only: %i[create destroy]
        post :route_list, to: "route_lists#apply"
        get :route_list_versions, to: "route_lists#versions"
        get :school_run_bill, to: "route_lists#bill"
        resources :stops, only: [] do
          resources :photos, controller: :trip_stop_photos, only: %i[create destroy]
        end
      end
      # Route changes (V9-R3): Tell Now / Change Time; who has seen it, Mark as Told (V9-D2)
      resources :route_changes, only: :show do
        patch :tell, on: :member
        post :told, on: :member
      end
      post "rate_cards/quote", to: "rate_cards#quote", as: :rate_card_quote

      # Bookings
      resources :bookings, only: %i[index show create update] do
        post :estimate, on: :collection
        # Payment (V3 F2): Issue Invoice / Invoice Extra Trips (pay before the trip), Invoice Booking (after the trip, per booking)
        member do
          post :issue_invoice
          post :invoice_booking
        end
        resources :attachments, controller: :booking_attachments, only: %i[create destroy]
        # Payment follow-up (V3 F4): Add Follow-up (no edit, no delete); a read-only invoice / credit note of the payment timeline
        resources :follow_ups, controller: :booking_follow_ups, only: :create
        get "invoices/:id", to: "booking_invoices#show", as: :invoice
        # Cancellations (V3 F1): cancel for the client, confirm / decline a customer's request, Accounting Steps
        resources :cancellations, controller: :booking_cancellations, only: :create do
          get :preview, on: :collection
          member do
            post :confirm
            post :decline
            get :accounting
            # Prepaid cancellation money (V3 F2): the refund paid back / the fee still due received
            post :mark_refunded
            post :mark_received
          end
        end
      end
      # Cancellation Policy: the company's (Bookings page) and a Managed Client's (own or the company's)
      resource :cancellation_policy, only: %i[show update]
      resources :booking_trips, only: [] do
        member do
          post :approve
          patch :reject
          patch :acknowledge
        end
      end
      resource :booking_notifications, only: :show do
        patch :seen
        get :preferences
        patch :preferences, action: :update_preferences
      end

      # Dry Runs page (V4-D3): the list, a record, what it collected as files, and "use" on the original trip
      resources :dry_runs, only: %i[index show] do
        member do
          get :export
          get :photos
          post "photos/:photo_id/use", action: :use_photo, as: :use_photo
          post "stops/:stop_id/use_note", action: :use_note, as: :use_note
          post :use_times
        end
      end

      # Bus Change Notices page (V4-E1): the list, Send (one or many), Delay To, Don't Send
      resources :bus_change_notices, only: :index do
        post :send, on: :collection, action: :send_many, as: :send
        post :delay, on: :collection
        post :drop, on: :member
      end

      # The bell's Trips section (Start Trip Early, dry run results, bus changes to tell / sent automatically)
      resource :trip_notifications, only: :show do
        patch :seen
      end

      # Rate Cards page
      resources :rate_cards, only: %i[index show new create update] do
        post :check, on: :collection
        member do
          post "overlaps/check", action: :check_overlap, as: :check_overlap
          patch :make_default
          patch :archive
          patch :unarchive
        end
      end
      resources :rate_card_assignments, only: %i[index update], param: :client_id

      # Public Booking Form settings (V7-E1)
      resource :public_booking_form, only: %i[show update]

      # School Run
      post "route_lists/review", to: "route_lists#review", as: :route_list_review
      resources :pickup_points, only: %i[index create update destroy]

      # Maintenance and notices
      resources :workshops, only: %i[index create update destroy]
      resources :maintenance_visits, only: %i[index new show create update destroy] do
        get :summary, on: :collection
        patch :cancel, on: :member
      end
      resources :notices, only: %i[index show create update destroy] do
        get :audiences, on: :collection
        member do
          patch :end_now
          post :duplicate
        end
      end
      resources :notice_templates, only: %i[index create update destroy]

      # Public (no sign-in): the Trip Tracking page
      namespace :public do
        get "tracking/:token", to: "tracking#show", as: :tracking
        get "share_forms/:token", to: "share_forms#show", as: :share_form
        post "share_forms/:token", to: "share_forms#create"
        # Public Booking Form page (V7-E2)
        get "booking_forms/:slug", to: "booking_forms#show", as: :booking_page
        post "booking_forms/:slug/estimate", to: "booking_forms#estimate", as: :booking_page_estimate
        post "booking_forms/:slug/requests", to: "booking_forms#requests", as: :booking_page_requests
        # Public booking link (V8-B2): the booker's page (Booking ID) and the passengers' view-only page
        get "bookings/:code", to: "booking_links#show", as: :booking_link
        post "bookings/:code/cancel", to: "booking_links#cancel", as: :booking_link_cancel
        post "bookings/:code/accept", to: "booking_links#accept", as: :booking_link_accept
        get "view/:view_code", to: "booking_links#view", as: :booking_view_link
        post "view/:view_code/:step", to: "booking_links#view_only", as: :booking_view_link_step, constraints: { step: /cancel|accept/ }
      end
      # What's new for the Driver app (driver) and the Convoy App (consumer), no sign-in
      get "apps/:app/releases", to: "public/app_releases#index", as: :app_store_releases
      # Convoy App splash tagline bank, no sign-in (before the namespace :convoy_app routes so it needs no token)
      get "app/taglines", to: "public/app_taglines#index", as: :app_taglines
      # Driver app region list (open / Coming soon), no sign-in
      get "driver/regions", to: "public/driver_regions#index", as: :driver_regions

      # Trip History
      get "trip_history", to: "trip_history#index", as: :trip_history
      get "trip_history/:id", to: "trip_history#show", as: :trip_history_run
      get "trip_history/:id/track", to: "trip_history#track", as: :trip_history_track
      post "trip_history/:id/notes", to: "trip_history#create_note", as: :trip_history_notes
      post "trip_history/:id/correction", to: "trip_history#correct", as: :trip_history_correction

      # Scheduler and runs
      resource :scheduler, only: :show, controller: :scheduler do
        get :assign_summary
        get :trip_search
      end
      resources :replacements, only: %i[index show create update destroy] do
        get :preview, on: :collection
      end
      # Driver Time Off blocks (V5-B1)
      resources :driver_time_offs, only: %i[index show create update destroy] do
        member do
          put "keeps/:occurrence_id", action: :keep, as: :keep
          delete "keeps/:occurrence_id", action: :unkeep
        end
      end
      resources :occurrences, only: %i[index show] do
        get :list, on: :collection
        member do
          patch :cancel
          patch :restore
          patch :end, action: :end_run
          patch :office_done
          post :issue
          delete :issue, action: :clear_issue
          patch :time
          patch :time_note
          post :time_files, action: :add_time_file
          delete "time_files/:file_id", action: :remove_time_file, as: :time_file
          get :move_preview
          post :move
          patch :regular_bus
          post :tracking_link
          post :parent_link
          delete :parent_link, action: :turn_off_parent_link
          get :passengers
          patch "passengers/:key", action: :mark_passenger, as: :mark_passenger
        end
      end
    end
  end
end
