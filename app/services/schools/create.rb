# New School: the postal code places it on the map through OneMap (the address defaults to OneMap's).
module Schools
  class Create < ApplicationService
    def initialize(params)
      @params = params
    end

    def call
      postal = @params[:postal].to_s.gsub(/\D/, "")
      raise Error.new("#{postal.presence || 'The postal code'} is not a 6-digit postal code. Enter all 6 digits", field: :postal) unless postal.match?(/\A\d{6}\z/)

      point = Geo::OneMap.lookup(postal) or raise Error.new("Postal code #{postal} was not found on OneMap. Check it", field: :postal)
      School.create!(@params.merge(postal:, address: @params[:address].presence || point[:address], lat: point[:lat], lng: point[:lng]))
    rescue Geo::OneMap::Unavailable
      raise Error, "OneMap cannot be reached. Try again in a moment"
    end
  end
end
