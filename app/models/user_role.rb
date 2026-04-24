# == Schema Information
#
# Table name: user_roles
#
#  id            :uuid             not null, primary key
#  user_id       :uuid             not null
#  role_id       :uuid             not null
#  account_id    :uuid
#  granted_by_id :uuid
#  granted_at    :datetime         default(CURRENT_TIMESTAMP)
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#
# account_id is nullable: global roles (type=user, e.g. super_admin, account_owner)
# apply across all accounts. Account-scoped roles (type=account) must set it.

class UserRole < ApplicationRecord
  belongs_to :user
  belongs_to :role
  belongs_to :account, optional: true
  belongs_to :granted_by, class_name: 'User', optional: true

  validates :user_id, uniqueness: { scope: %i[role_id account_id] }
  # Account-scoped roles (type=account) require account_id. This validation is
  # deferred until Fase 1.5 wires Current.account into callers — adding it now
  # breaks legacy callsites that don't yet know which account to pass.

  scope :for_user, ->(user) { where(user: user) }
  scope :for_role, ->(role) { where(role: role) }
  scope :for_account, ->(account) { where(account: account) }
  scope :global, -> { where(account_id: nil) }
  scope :system_roles, -> { joins(:role).where(roles: { system: true }) }
  scope :account_roles, -> { joins(:role).where(roles: { system: false }) }

  before_validation :set_granted_at, on: :create

  def self.assign_role_to_user(user, role, granted_by = nil, account: nil)
    find_or_create_by(
      user_id: user.id,
      role_id: role.id,
      account_id: account&.id
    ) do |user_role|
      user_role.granted_by = granted_by
      user_role.granted_at = Time.current
    end
  end

  def self.remove_role_from_user(user, role, account: nil)
    where(user: user, role: role, account_id: account&.id).destroy_all
  end

  def self.user_has_role?(user, role_key, account: nil)
    scope = joins(:role).where(user: user, roles: { key: role_key })
    scope = scope.where(account_id: account&.id) if account
    scope.exists?
  end

  def self.user_permissions(user, account = nil)
    scope = joins(role: :role_permissions_actions).where(user: user)
    scope = scope.where('user_roles.account_id = ? OR user_roles.account_id IS NULL', account.id) if account
    scope.pluck('role_permissions_actions.permission_key').uniq
  end

  def role_name
    role.name
  end

  def role_display_name
    role.display_name
  end

  def system_role?
    role.system_role?
  end

  def account_role?
    !role.system_role?
  end

  private

  def set_granted_at
    self.granted_at ||= Time.current
  end
end