require "rails_helper"

RSpec.describe MailDesigns::Erb do
  def convert(source) = described_class.convert(source, "e00_test/email.mjml")

  it "turns fields into instance variables" do
    expect(convert("Hi {{ contact_name }}, {{code}}")).to eq("Hi <%= @contact_name %>, <%= @code %>")
  end

  it "turns if markers into ERB" do
    expect(convert("<!-- if reason = reset -->A<!-- end if --><!-- if late_fee -->B<!-- end if -->"))
      .to eq(%(<% if @reason.to_s == "reset" %>A<% end %><% if @late_fee.present? %>B<% end %>))
  end

  it "reads the fields of an each row from the row" do
    expect(convert("<!-- each lines --><td>{{date}}</td><!-- if note --><i>{{note}}</i><!-- end if --><!-- end each -->"))
      .to eq("<% @lines.each do |row| %><td><%= row[:date] %></td><% if row[:note].present? %><i><%= row[:note] %></i><% end %><% end %>")
  end

  it "leaves MJML's Outlook comments alone" do
    source = "<!--[if mso | IE]><table><![endif]-->"
    expect(convert(source)).to eq(source)
  end

  it "refuses broken markers" do
    expect { convert("<!-- if code -->x") }.to raise_error(described_class::Error, /if has no end/)
    expect { convert("x<!-- end each -->") }.to raise_error(described_class::Error, /without an open each/)
    expect { convert("{{ user.name }}") }.to raise_error(described_class::Error, /unknown marker/)
    expect { convert("<!-- each a --><!-- each b --><!-- end each --><!-- end each -->") }
      .to raise_error(described_class::Error, /inside another each/)
  end
end

RSpec.describe MailDesigns::Build do
  it "links design images by absolute URL helper" do
    html = %(<img src="images/logo.png" alt="Convoy" /><img src="https://x.test/a.png" />)
    expect(described_class.link_images(html, { "logo.png" => "logo-1a2b3c4d.png" }, "e01/email.mjml"))
      .to eq(%(<img src="<%= mail_image_url("logo-1a2b3c4d.png") %>" alt="Convoy" /><img src="https://x.test/a.png" />))
  end

  it "refuses an image that is not in mail_designs/images" do
    expect { described_class.link_images(%(<img src="images/x.png">), {}, "e01/email.mjml") }
      .to raise_error(MailDesigns::Erb::Error, /no image mail_designs\/images\/x.png/)
  end
end
