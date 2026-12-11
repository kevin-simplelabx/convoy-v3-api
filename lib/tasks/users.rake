namespace :users do
  # Production has no seeded users (db/seeds.rb): this makes the first Convoy Admin. Asks for the password so it never
  # sits in a file or the shell history. On production:
  #   bin/kamal app exec -i --reuse -d production "bin/rails users:create_convoy_admin"
  desc "Create a Convoy Admin (asks for email, name and password)"
  task create_convoy_admin: :environment do
    require "io/console"

    ask = ->(label, secret: false) { print "#{label}: "; (secret && $stdin.tty? ? $stdin.noecho(&:gets).tap { puts } : $stdin.gets).to_s.strip }
    email = ask.("Email").downcase
    abort "#{email} already has an account" if User.kept.exists?(email:)
    name = ask.("Name").presence || "Convoy Admin"
    password = ask.("Password (8+ characters)", secret: true)
    abort "Passwords do not match" unless ask.("Password again", secret: true) == password

    user = User.new(email:, name:, role: :convoy_admin, company: nil, password:)
    abort user.errors.full_messages.to_sentence unless user.save
    puts "Convoy Admin #{user.email} created: sign in to Convoy OS with it."
  end
end
