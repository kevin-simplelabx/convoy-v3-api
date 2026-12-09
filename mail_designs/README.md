# Email designs (MJML)

Source of every email the API sends. Format and the list of emails: `gaps.md` § 2. The files here are placeholders in
that format until the design team delivers; their folders replace these one for one.

- `manifest.yml`: design folder → mailer template (`<mailer>/<action>`). Folders not listed are not built yet.
- Build: `npm install` once, then `bin/rails mail:build` → `app/views/<mailer>/<action>.html.erb`, `.text.erb`,
  `<action>_subject.text.erb`. Commit the output; never edit it by hand.
- Data: the mailer sets one instance variable per field of `gaps.md` § 2.2 (`{{code}}` → `@code`), already formatted;
  `<!-- each lines -->` rows are hashes with symbol keys.
- Check: `bin/rails mail:build`, then `/rails/mailers` (development) and `bundle exec rspec spec/mailers`.
