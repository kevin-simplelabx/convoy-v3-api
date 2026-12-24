# Convoy App › Stop Photos (the HTML's Live help card, phBrief sheet, stopPhotos page, spAdd / spSend; decision R22): an
# open photo request of the company (School Bus › Stop Library › Photo Requests) for the stop of a Family child, aimed at
# parents (parents / both, or this child's parent), asks for up to 3 photos, each with an optional arrow at the waiting
# spot. They become pending stop_photo_submissions (role parent, source app) for the company's review; only an accepted
# photo becomes the point's photo, so other families see nothing before the check. One batch waits per Family per
# request (user 2026-11-30); the request's max still closes it. Stops = the child's pick-up and drop-off stops on the next
# bus day.
#   StopPhotos.new(member).asks / .ask_at(company, stop_point_id) / .send!(request_id, photos:, arrows:, street_view_url:)
module ConvoyApp
  module Parents
    class StopPhotos
      Error = ApplicationService::Error

      MAX = 3
      STOP_LOOKAHEAD = 60
      ARROW = { lift: 0.18, color: "#FF3D17" }.freeze # the HTML's arrow: from 0.18 above the tapped spot down to it
      # Same wording as the Convoy OS photo request message (HTML D.photoBrief).
      BRIEF = { title: "Help other families find this stop",
                body: "We need your help to clearly show where this pick-up point is, so other families can find it easily and board safely. " \
                      "Thank you for contributing.",
                tips: [ "Take it in daylight so the photo is clear", "Stand about 10 m away and take a wide shot of the area",
                        "Keep the pick-up point in the middle of the photo", "Send up to 3 photos from different angles. You can add an arrow" ] }.freeze

      def initialize(member)
        @household = member.household
        @account = member.app_account
        @account_ids = @household.members.select(&:active?).filter_map(&:app_account_id)
      end

      # Every open ask at the Family's children's stops, each read inside its company.
      def asks
        RiderRequest.kids(@household).group_by(&:company).flat_map do |company, kids|
          Parents.within(company) { found(kids).map { |req, at| card(req, at, company) } }
        end
      end

      # The ask at one stop point (Live Tracking's own stop), inside that company; nil when none.
      def ask_at(company, stop_point_id)
        return unless stop_point_id

        kids = RiderRequest.kids(@household).select { it.company.id == company.id }
        found(kids).find { |req, _| req.stop_point_id == stop_point_id }&.then { |req, at| card(req, at, company) }
      end

      def send!(request_id, photos:, arrows: nil, street_view_url: nil)
        RiderRequest.kids(@household).group_by(&:company).each do |company, kids|
          hit = Parents.within(company) { found(kids).find { |req, _| req.id == request_id.to_i } }
          next unless hit

          return Parents.within(company) { save(hit[0], hit[1], company, photos, arrows, street_view_url) }
        end
        raise ActiveRecord::RecordNotFound
      end

      private

      def name_of(company) = company.short_name.presence || company.name

      # [request, { stop:, kids: }] for open parent requests at the children's stops (and requests where this Family's
      # photos still wait, so the card keeps saying "sent").
      def found(kids)
        at = {}
        kids.each do |kid|
          fr = FamilyRider.find_by(family: kid.family, rid: kid.rider.rid) or next
          ride = Ride.new(kid.dependant, fr)
          next unless ride.present?

          ride.sessions.each do |s|
            stop = stop_of(ride, s)
            next unless stop&.stop_point_id

            e = at[stop.stop_point_id] ||= { stop:, kids: [], rider_ids: [] }
            e[:kids] |= [ kid.dependant ]
            e[:rider_ids] |= [ kid.rider.id ]
          end
        end
        return [] if at.empty?

        waiting = StopPhotoSubmission.where(status: "pending", app_account_id: @account_ids).select(:stop_photo_request_id)
        StopPhotoRequest.where(stop_point_id: at.keys).merge(StopPhotoRequest.open.or(StopPhotoRequest.where(id: waiting)))
                        .includes(:submissions).order(:id).filter_map do |req|
          e = at[req.stop_point_id]
          parents = %w[parents both].include?(req.audience) || (req.audience == "parent" && e[:rider_ids].include?(req.school_rider_id))
          [ req, e ] if parents
        end
      end

      # The child's stop on the next bus day; in a school break (no bus day within Ride's 15 days) the stop of the plan that
      # runs first in the next 60 days, so a request still reaches the Family.
      def stop_of(ride, session)
        return ride.place(session)&.dig(:stop) if ride.date

        today = Date.current
        from = SchoolPlan.where(school: ride.school, session:).running_between(today, today + STOP_LOOKAHEAD).minimum(:effective_from) or return
        start = [ from, today ].max
        (0..6).lazy.map { ride.place(session, start + it)&.dig(:stop) }.find(&:itself)
      end

      def pending(req) = req.submissions.select { it.status == "pending" && @account_ids.include?(it.app_account_id) }

      def card(req, at, company)
        name = name_of(company)
        mine = pending(req)
        room = [ req.max_submissions - req.live_count, 0 ].max
        { id: req.id, stop: { name: at[:stop].name }, children: at[:kids].map(&:first_name), company: Parents.company_json(company),
          title: "#{name} asks for your help", short: "Help wanted: a photo of your stop", sub: "#{name} asks families at #{at[:stop].name}",
          brief: BRIEF.merge(foot: "#{name} reviews every photo before it shows to other families at this stop."),
          check_text: "#{name} checks them before other families see them",
          max_photos: [ MAX, room ].min, can_send: req.status == "open" && mine.empty? && room.positive?,
          sent: mine.any? ? { count: mine.size, at: mine.map(&:submitted_at).max, text: "Thank you. #{photos(mine.size)} sent to #{name} to review before they show here" } : nil }
      end

      def photos(n) = "#{n} #{n == 1 ? 'photo' : 'photos'}"

      def save(req, at, company, files, arrows, street_view_url)
        name = name_of(company)
        list = Array(files).select { it.respond_to?(:original_filename) }
        raise Error.new("Add at least one photo", field: :photos, code: "required") if list.empty?
        raise Error.new("You can send up to #{MAX} photos at a time. Remove some and send again", field: :photos) if list.size > MAX

        marks = annotations(arrows, list.size)
        url = street_view_url.to_s.strip.presence
        raise Error.new("Street View link must start with http:// or https://", field: :street_view_url) if url && !url.match?(%r{\Ahttps?://}i)

        req.with_lock do
          raise Error.new("#{name} has closed this request. Thank you", code: "closed") unless req.status == "open"
          raise Error.new("Your photos are waiting for #{name}'s check. You can send more once they are checked", code: "pending") if req.submissions.reload.any? { it.status == "pending" && @account_ids.include?(it.app_account_id) }

          live = req.live_count
          room = req.max_submissions - live
          raise Error.new("#{name} has all the photos it needs. Thank you", code: "full") unless room.positive?

          sent = list.first(room)
          sent.each_with_index do |file, i|
            req.submissions.create!(photo: file, annotations: marks[i], submitted_by_name: @account.display_name, role: "parent", source: "app",
                                    street_view_url: url, submitted_at: Time.current, batch_index: i + 1, batch_size: sent.size, app_account: @account)
          end
          req.update!(status: "closed") if live + sent.size >= req.max_submissions
          { message: "Thank you. #{photos(sent.size)} sent to #{name}", ask: card(StopPhotoRequest.includes(:submissions).find(req.id), at, company) }
        end
      end

      # arrows: one per photo (null = none), each { x, y } from 0 to 1 on the photo; JSON text in a multipart form. Stored as
      # the OS editor's arrow (x1, y1, x2, y2, color), as the HTML sends it.
      def annotations(arrows, count)
        list = arrows.is_a?(String) ? JSON.parse(arrows.presence || "[]") : Array(arrows)
        Array.new(count) do |i|
          a = list[i]
          a = a.to_unsafe_h if a.respond_to?(:to_unsafe_h)
          next nil if a.blank?

          x = Float(a["x"] || a[:x])
          y = Float(a["y"] || a[:y])
          raise Error.new("Arrows need x and y from 0 to 1", field: :arrows) unless x.between?(0, 1) && y.between?(0, 1)

          [ { x1: x, y1: [ y - ARROW[:lift], 0 ].max.round(4), x2: x, y2: y, color: ARROW[:color] } ]
        end
      rescue JSON::ParserError, ArgumentError, TypeError
        raise Error.new("Arrows need x and y from 0 to 1", field: :arrows)
      end
    end
  end
end
