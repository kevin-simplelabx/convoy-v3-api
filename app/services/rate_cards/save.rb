# Create or edit a rate card from the edit page (the whole card each time; children are replaced, periods sent with their
# id are kept). The first active card becomes the default. Returns the card; overlaps never stop a save.
module RateCards
  class Save < ApplicationService
    def initialize(card:, params:, lock_version: nil, user: nil)
      @card = card
      @params = params
      @lock_version = lock_version
      @user = user
    end

    # Children are replaced, so check the lock first and always write the card (bumps lock_version).
    def self.touch!(card, lock_version)
      raise ActiveRecord::StaleObjectError.new(card, "update") if lock_version.present? && lock_version.to_i != card.lock_version

      card.update!(updated_at: Time.current)
    end

    def call
      RateCard.transaction do
        before = @card.periods.map(&:id)
        if @card.persisted?
          self.class.touch!(@card, @lock_version)
          clear_children
        end
        form = Form.new(@card, @params).build
        raise Error, form.errors.first unless form.valid?

        @card.default_card = true if @card.new_record? && !RateCard.active.exists?(default_card: true)
        @card.periods.destroy(*form.dropped) if form.dropped.any?
        @card.save!
        form.periods.each(&:save!) # a kept period is not saved with the card
        RatePeriods.save_checks!(@card, form.periods, form.checked_overlaps, @user)
        log(RatePeriods.order_text(before, form.periods))
        @card
      end
    end

    private

    def log(comment) = comment && @card.audits.create!(action: "update", comment:, audited_changes: {})

    def clear_children
      @card.amounts.delete_all
      @card.distance_bands.delete_all
      RateCardRange.where(period: @card.periods).delete_all
      RateCardRate.where(period: @card.periods).delete_all
      @card.card_vehicle_types.delete_all
      @card.association(:periods).reset
      @card.association(:distance_bands).reset
      @card.association(:amounts).reset
      @card.association(:card_vehicle_types).reset
    end
  end
end
