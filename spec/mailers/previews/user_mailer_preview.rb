# Preview at /rails/mailers/user_mailer (development).
class UserMailerPreview < ActionMailer::Preview
  def reset_password = UserMailer.reset_password(User.new(name: "Kevin Tan", email: "kevin@simpledrive.sg"), "abc123")
end
