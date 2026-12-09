# Email designs (MJML)

Source of every email the API sends: the design team's folders (delivered 09/12/2026 from
`Convoy Project V3/convoy-emails`; their notes and the E14 / E15 spec: `SPEC-E14-E15.md`). Who gets each email and when:
`.notes/domains/emails.md`, `.api-documents/emails.md`.

- `manifest.yml`: design folder → mailer template (`<mailer>/<action>`).
- Build: `npm install` once, then `bin/rails mail:build` → `app/views/<mailer>/<action>.html.erb`, `.text.erb`,
  `<action>_subject.text.erb`. Commit the output; never edit it by hand. A new delivery from the team replaces these
  folders one for one, then rebuild.
- Data: the mailer sets one instance variable per field of the design's `sample.json` (`{{code}}` → `@code`), already
  formatted (`MailFormat`); `<!-- each lines -->` rows are hashes with symbol keys.
- Check: `bin/rails mail:build`, then `/rails/mailers` (development) and `bundle exec rspec spec/mailers`.
