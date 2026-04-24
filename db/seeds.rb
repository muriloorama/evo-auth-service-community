# This file seeds RBAC roles and permissions required by the application.

puts "🌱 Seeding Evo Auth Service (Community)..."

# Seed RBAC system
puts "📋 Seeding RBAC system..."
require_relative 'seeds/rbac'
puts "✅ Seeded RBAC system with roles, actions and permissions"
puts "   - Roles: #{Role.count}"
puts "   - Role Permission Actions: #{RolePermissionsAction.count}"

puts "🏢 Seeding default account..."
unless Account.exists?
  Account.create!(
    name: 'Evolution Community',
    domain: 'localhost',
    support_email: 'support@evolution.com',
    locale: 'en',
    status: 'active'
  )
end
default_account = Account.order(:created_at).first
puts "✅ Account: #{default_account.name} (ID: #{default_account.id})"

puts ""
puts "🚀 Run the setup wizard at /setup to create the first admin user."
