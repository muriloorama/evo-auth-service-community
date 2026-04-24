result = SetupBootstrapService.call(
  first_name: 'Murilo',
  last_name:  'Admin',
  email:      'muriloa@gmail.com',
  password:   'Test123!@#'
)

user    = result[:user]
account = result[:account]
roles   = user.user_roles.includes(:role).map { |ur| "#{ur.role.key}#{ur.account_id ? "@#{ur.account_id[0..7]}" : ''}" }.join(', ')

puts '--- Bootstrap result ---'
puts "User:           #{user.email} (#{user.id})"
puts "Account:        #{account.name} (#{account.id})"
puts "Roles:          #{roles}"
puts "Active account: #{user.active_account_id}"
