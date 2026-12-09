module AppReleases
  # Create or update a release together with its highlights (the whole list is replaced, in the order given).
  class Save < ApplicationService
    def initialize(release:, attributes:, items:, user:)
      @release = release
      @attributes = attributes
      @items = items
      @user = user
    end

    def call
      raise ApplicationService::Error, "Add at least one highlight" if @items.empty?
      raise ApplicationService::Error, "A release has up to #{AppRelease::MAX_ITEMS} highlights" if @items.size > AppRelease::MAX_ITEMS

      AppRelease.transaction do
        @release.created_by ||= @user
        @release.updated_by = @user
        @release.assign_attributes(@attributes)
        @release.save!
        @release.items.destroy_all
        @items.each.with_index(1) { |attrs, position| @release.items.create!(attrs.merge(position:)) }
      end
      @release.items.reset
      @release
    end
  end
end
