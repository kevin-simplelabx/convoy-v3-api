# Saves the Public Booking Form settings (V7-E1); only what is sent changes. A replaced short name goes to old_slugs so
# links already shared still work; no company can take a short name another company has or had.
module PublicBookingForms
  class Save < ApplicationService
    BOOLEAN = ActiveModel::Type::Boolean.new

    def initialize(params:, user:)
      @params = params.to_h.symbolize_keys
      @user = user
    end

    def call
      PublicBookingForm.transaction do
        # One slug check + write at a time: old_slugs has no unique index.
        PublicBookingForm.connection.execute("SELECT pg_advisory_xact_lock(hashtext('public_booking_form_slug'))")
        @form = PublicBookingForm.current
        assign_flags
        assign_slug if @params.key?(:slug)
        check_slug
        assign_card if @params.key?(:rate_card_id)
        type_ids = picked_type_ids
        @form.assign_attributes(set_by: @user, set_at: Time.current)
        @form.save!
        replace_types(type_ids)
        @form
      end
    end

    private

    def assign_flags
      %i[enabled show_estimate].each do |key|
        @form[key] = BOOLEAN.cast(@params[key]) if @params.key?(key)
      end
    end

    def assign_slug
      # Spaces and signs are dropped first, as the input box does, so "Simple Co" keeps its "co".
      slug = PublicBookingForm.slugify(@params[:slug].to_s.downcase.gsub(/[^a-z0-9]/, ""))
      raise Error.new("Enter the short name for the link, for example simpledrive. Use letters and numbers only", code: "slug_required", field: :slug) if slug.blank?

      previous = @form.slug
      # Newest last; only the last OLD_SLUGS_KEPT are kept.
      if @form.persisted? && previous != slug
        @form.old_slugs = ((@form.old_slugs - [ previous, slug ]) + [ previous ]).last(PublicBookingForm::OLD_SLUGS_KEPT)
      end
      @form.slug = slug
    end

    def check_slug
      return unless @form.new_record? || @form.slug_changed?
      return unless PublicBookingForm.slug_taken?(@form.slug, company_id: @form.company_id)

      raise Error.new("#{@form.slug} is used by another company. Enter a different short name for the link", code: "slug_taken", field: :slug)
    end

    # nil (or the default card) = follow the company's default card.
    def assign_card
      id = @params[:rate_card_id].presence
      return @form.rate_card = nil if id.nil?

      card = RateCard.active.find_by(id:)
      raise Error.new("That rate card is not available any more. Pick a rate card from the list", field_code: "not_in_list", field: :rate_card_id) if card.nil?

      @form.rate_card = card.default_card? ? nil : card
    end

    def picked_type_ids
      settings = Settings.new(@form)
      ids = @params.key?(:vehicle_type_ids) ? requested_type_ids(settings) : settings.vehicle_type_ids
      raise Error.new("Pick at least one vehicle type people can ask for on the form", code: "vehicle_type_required", field: :vehicle_type_ids) if ids.empty?

      ids
    end

    def requested_type_ids(settings)
      ids = Array(@params[:vehicle_type_ids]).compact_blank.map(&:to_i).uniq
      raise Error.new("One of the vehicle types is not one your company offers. Pick vehicle types from the list", field_code: "not_in_list", field: :vehicle_type_ids) unless (ids - settings.types.map(&:id)).empty?

      ids
    end

    def replace_types(ids)
      current = @form.offered_types.to_a
      current.reject { |row| ids.include?(row.vehicle_type_id) }.each { |row| @form.offered_types.destroy(row) }
      (ids - current.map(&:vehicle_type_id)).each { |id| @form.offered_types.create!(vehicle_type_id: id) }
    end
  end
end
