namespace :mail do
  desc "Build the mailer templates in app/views from the MJML designs in mail_designs/ (needs `npm install`)"
  task build: :environment do
    MailDesigns::Build.call.each { puts "wrote #{it.relative_path_from(Rails.root)}" }
  end
end
