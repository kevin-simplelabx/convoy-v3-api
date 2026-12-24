# V8-E2: the part of a streamed JSON answer that is already complete. Cuts the text back to the last point where every
# value so far is whole (after "{" / "[", before a "," or after a closing bracket), closes the open brackets and parses.
# A value still being written (a half name, a half row) is left out, so progress never shows a detail that was not read.
module Ai
  module PartialJson
    CLOSE = { "{" => "}", "[" => "]" }.freeze

    module_function

    # → Hash / Array, or nil when nothing complete has arrived yet.
    def parse(text)
      text = text.to_s
      return nil if text.blank?

      begin
        return JSON.parse(text)
      rescue JSON::ParserError
        nil
      end

      cut, stack = last_cut(text)
      return nil unless cut

      JSON.parse(text[0...cut] + stack.reverse.map { CLOSE[it] }.join)
    rescue JSON::ParserError
      nil
    end

    # [index, open brackets] of the last safe cut.
    def last_cut(text)
      stack = []
      in_string = escaped = false
      best = nil
      text.each_char.with_index do |c, i|
        if in_string
          if escaped then escaped = false
          elsif c == "\\" then escaped = true
          elsif c == '"' then in_string = false
          end
          next
        end

        case c
        when '"' then in_string = true
        when "{", "[" then
          # An empty item in a list would count as found: in a list, the cut before its "," (or after "[") stays.
          best = [ i + 1, stack.dup << c ] unless stack.last == "["
          stack << c
        when "}", "]" then
          stack.pop
          best = [ i + 1, stack.dup ] if stack.any?
        when "," then best = [ i, stack.dup ]
        end
      end
      best
    end
  end
end
