# A vehicle rental agreement (Vehicles > Rental Agreement: Convoy AI fills the empty rental fields).
module Ai
  module Readers
    class RentalAgreement < Base
      ask <<~TEXT
        This should be a vehicle rental or lease agreement for a bus or car in Singapore (it may be a scanned image, read
        the text in it). Fill every key: is_agreement (true or false), plate (vehicle registration no., uppercase, no
        spaces), rental_company (the company that rents the vehicle out), monthly_price (rent a month as a plain number
        like 3200.00, without GST unless only a GST-inclusive price is shown), starts_on (rental start date), ends_on
        (rental end date; empty when the agreement has no end). Write every date as YYYY-MM-DD. Use an empty string for
        anything not shown. Do not guess.
      TEXT
      reply Ai::Schema.object(is_agreement: :boolean, plate: :string, rental_company: :string, monthly_price: :string,
                              starts_on: :string, ends_on: :string)
      thinking :low

      def clean(r)
        raise ApplicationService::Error, "This does not look like a rental agreement" if r[:is_agreement] == false

        { plate: plate(r[:plate]), rental_company: str(r[:rental_company]), monthly_price: number(r[:monthly_price]),
          starts_on: date(r[:starts_on]), ends_on: date(r[:ends_on]) }.compact
      end
    end
  end
end
