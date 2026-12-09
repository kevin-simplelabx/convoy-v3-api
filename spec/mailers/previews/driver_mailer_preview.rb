# Preview at /rails/mailers/driver_mailer (development).
class DriverMailerPreview < ActionMailer::Preview
  DriverMailer::PURPOSES.each do |purpose|
    define_method(purpose) { DriverMailer.code("eric.pang@gmail.com", "482913", purpose) }
  end
end
