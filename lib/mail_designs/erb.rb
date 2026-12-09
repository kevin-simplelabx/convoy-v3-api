# The data markers of the design files (gaps.md § 2.1) as ERB: {{field}} → <%= @field %>, <!-- if x = y --> /
# <!-- if x --> / <!-- end if -->, <!-- each list --> / <!-- end each -->. Inside an each, {{field}} is the row's field
# (rows are hashes with symbol keys). MJML's own Outlook comments (<!--[if mso]>) are left alone.
module MailDesigns
  class Erb
    class Error < StandardError; end

    TOKEN = /
      \{\{\s*(?<field>[a-z_]\w*)\s*\}\}
      | <!--\s*(?:(?<close>end\s+(?:if|each))|if\s+(?<cond>[^>]+?)|each\s+(?<list>[a-z_]\w*))\s*-->
    /x
    CONDITION = /\A(?<name>[a-z_]\w*)(?:\s*=\s*["']?(?<value>[^"']*?)["']?)?\z/

    def self.convert(source, name) = new(source, name).convert

    def initialize(source, name)
      @source = source
      @name = name
      @open = []
    end

    def convert
      out = @source.gsub(TOKEN) { replace(Regexp.last_match) }
      fail!("#{@open.last} has no end") if @open.any?
      fail!("unknown marker #{out[/\{\{[^}]*\}\}/]}") if out.include?("{{")
      out
    end

    private

    def replace(m)
      if m[:field] then "<%= #{value(m[:field])} %>"
      elsif m[:list] then open_each(m[:list])
      elsif m[:cond] then open_if(m[:cond])
      else close(m[:close].split.last)
      end
    end

    def open_if(cond)
      c = CONDITION.match(cond.strip) || fail!("cannot read <!-- if #{cond} -->")
      @open << "if"
      c[:value] ? %(<% if #{value(c[:name])}.to_s == "#{c[:value]}" %>) : "<% if #{value(c[:name])}.present? %>"
    end

    def open_each(list)
      fail!("<!-- each #{list} --> inside another each") if @open.include?("each")
      @open << "each"
      "<% @#{list}.each do |row| %>"
    end

    def close(kind)
      fail!("<!-- end #{kind} --> without an open #{kind}") unless @open.last == kind
      @open.pop
      "<% end %>"
    end

    def value(field) = @open.include?("each") ? "row[:#{field}]" : "@#{field}"

    def fail!(message) = raise(Error, "#{@name}: #{message}")
  end
end
