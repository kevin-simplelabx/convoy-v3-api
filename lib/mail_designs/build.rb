# Builds the mailer templates from the design team's MJML files in mail_designs/ (format: gaps.md § 2.1). For each
# folder in mail_designs/manifest.yml: email.mjml → <mailer>/<action>.html.erb (compiled by the mjml npm package),
# email.txt → <action>.text.erb, subject.txt → <action>_subject.text.erb (ApplicationMailer#designed_mail). The output
# is committed: production renders plain ERB, Node is only needed where `bin/rails mail:build` runs (`npm install`).
# Images (mail_designs/images, `src="images/logo.png"`) are copied to public/mail with a content digest in the name
# (served with a 1-year cache) and linked by absolute URL (mail_image_url, APP_HOST).
require "open3"
require "digest"

module MailDesigns
  class Build
    ROOT = Rails.root.join("mail_designs")
    MJML = Rails.root.join("node_modules/.bin/mjml")
    VIEWS = Rails.root.join("app/views")
    PUBLIC = Rails.root.join("public/mail")
    IMAGE_SRC = /(?<=src=")images\/([^"]+)(?=")/

    def self.call = new.call

    # Returns the written paths.
    def call
      raise Erb::Error, "mjml not installed: run `npm install`" unless MJML.exist?

      @images = copy_images
      @images.values.map { PUBLIC.join(it) } + manifest.flat_map { |folder, target| build(folder, target) }
    end

    # src="images/logo.png" → src="<%= mail_image_url("logo-1a2b3c4d.png") %>" (names = { "logo.png" => "logo-1a2b3c4d.png" }).
    def self.link_images(html, names, file)
      html.gsub(IMAGE_SRC) do
        name = names[Regexp.last_match(1)] || raise(Erb::Error, "#{file}: no image mail_designs/images/#{Regexp.last_match(1)}")
        %(<%= mail_image_url("#{name}") %>)
      end
    end

    def manifest = YAML.load_file(ROOT.join("manifest.yml"))

    private

    def build(folder, target)
      dir = ROOT.join(folder)
      html = self.class.link_images(compile(dir.join("email.mjml")), @images, "#{folder}/email.mjml")
      {
        "#{target}.html.erb" => html,
        "#{target}.text.erb" => dir.join("email.txt").read,
        "#{target}_subject.text.erb" => dir.join("subject.txt").read.strip
      }.map do |file, source|
        path = VIEWS.join(file)
        FileUtils.mkdir_p(path.dirname)
        path.write(header(folder) + Erb.convert(source, "#{folder}/#{file}").chomp + "\n")
        path
      end
    end

    def compile(file)
      out, err, status = Open3.capture3(MJML.to_s, file.to_s, "-s", "--config.validationLevel", "strict")
      raise Erb::Error, "#{file.relative_path_from(Rails.root)}: #{err.presence || out}" unless status.success?

      out
    end

    def copy_images
      FileUtils.rm_rf(PUBLIC)
      FileUtils.mkdir_p(PUBLIC)
      Dir[ROOT.join("images/**/*.{png,jpg,jpeg,gif}")].sort.to_h do |path|
        name = Pathname(path).relative_path_from(ROOT.join("images")).to_s
        built = "#{name.delete_suffix(File.extname(name)).tr('/', '-')}-#{Digest::SHA256.file(path).hexdigest[0, 8]}#{File.extname(name)}"
        FileUtils.cp(path, PUBLIC.join(built))
        [ name, built ]
      end
    end

    def header(folder) = "<%# Built from mail_designs/#{folder} by bin/rails mail:build. Edit the design, not this file. -%>\n"
  end
end
