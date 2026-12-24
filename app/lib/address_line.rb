# The address of a place for a line of text, left out when it says the same as the name (V8-G1; port of `addrLine` in
# Convoy Project V8/logic/route.js). Capitals, punctuation, the word Singapore and the postal code do not count; a name
# that already holds the whole address counts as the same. The JSON keeps `address`: this only shapes server-made text.
module AddressLine
  module_function

  # The address to show beside `name`, or nil when there is none or it repeats the name.
  def distinct(name, address)
    address = address.to_s.strip
    return if address.empty?

    shown = squash(address)
    if shown.empty? # only "Singapore" and / or a postal code: a postal code the name already has is the same
      postal = address[/\d{6}/]
      return postal && name.to_s.include?(postal) ? nil : address
    end

    own = squash(name)
    same = own == shown || " #{own} ".include?(" #{shown} ")
    same ? nil : address
  end

  # "name | address", or just the name, for a single line.
  def join(name, address, separator = ", ")
    [ name.to_s.strip.presence, distinct(name, address) ].compact.join(separator)
  end

  def squash(text)
    text.to_s.downcase.gsub(/\bsingapore\b/, " ").gsub(/\b\d{6}\b/, " ").gsub(/[^a-z0-9À-￿]+/, " ").strip
  end
end
