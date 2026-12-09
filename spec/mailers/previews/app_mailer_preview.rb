# Preview at /rails/mailers/app_mailer (development).
class AppMailerPreview < ActionMailer::Preview
  AppMailer::CODE_PURPOSES.each do |purpose|
    define_method("code_#{purpose}") { AppMailer.code("rachel.tan@gmail.com", "482913", purpose) }
  end

  def identity_moved = AppMailer.identity_moved("rachel.tan@gmail.com", "+65 9188 2045")
  def email_changed = AppMailer.email_changed("rachel.tan@gmail.com", "rachel.t@outlook.com")
  def delete_requested = AppMailer.delete_requested("rachel.tan@gmail.com", Date.new(2027, 1, 3))
end
