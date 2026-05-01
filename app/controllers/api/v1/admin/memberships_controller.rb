## Manages who has access to a given account.
# Create = invite a user (existing or new) to the account with a specific role.
# Destroy = revoke access (drops the UserRole row).
#
# POST   /api/v1/admin/accounts/:account_id/memberships
# GET    /api/v1/admin/accounts/:account_id/memberships
# DELETE /api/v1/admin/accounts/:account_id/memberships/:user_id
class Api::V1::Admin::MembershipsController < Api::V1::Admin::BaseController
  before_action :set_account

  def index
    memberships = @account.user_roles
                          .includes(:user, :role, :granted_by)
                          .order(granted_at: :desc)
    success_response(
      data: { memberships: memberships.map { |ur| serialize(ur) } },
      message: 'Memberships retrieved'
    )
  end

  def create
    email    = params[:email]&.strip&.downcase
    role_key = params[:role_key].presence || 'agent'

    return validation_error('email is required')    if email.blank?
    return validation_error('role_key is required') if role_key.blank?

    role = Role.find_by(key: role_key)
    return validation_error("role '#{role_key}' not found") unless role

    # FeatureGate — cap number of "agent" memberships per workspace.
    # Other roles (admin, super_admin) bypass the cap. nil cap = unlimited.
    if role_key == 'agent' && (cap = AccountFeatureGate.limit(@account, 'limits.max_agents'))
      current = @account.user_roles.joins(:role).where(roles: { key: 'agent' }).count
      if current >= cap
        return error_response(
          ApiErrorCodes::VALIDATION_ERROR,
          "Workspace atingiu o limite de operadores (#{cap}).",
          status: :unprocessable_entity
        )
      end
    end

    user, newly_created = find_or_invite_user(email)
    return unless user # find_or_invite_user already rendered on failure

    # Global roles (type=user, e.g. super_admin) are platform-wide — they are
    # stored with account_id: nil. The URL's :account_id is only used as the
    # "source screen" context; the membership isn't scoped to it.
    membership_account = role.account_type? ? @account : nil
    membership = UserRole.assign_role_to_user(user, role, current_user, account: membership_account)

    success_response(
      data: {
        membership: serialize(membership.reload),
        invited: newly_created,
        global: !role.account_type?
      },
      message: newly_created ? 'User invited and role granted' : 'Role granted',
      status: :created
    )
  end

  def destroy
    user = User.find(params[:user_id] || params[:id])
    removed = UserRole.where(user: user, account_id: @account.id).destroy_all

    if removed.any?
      success_response(data: {}, message: 'Membership revoked')
    else
      error_response(
        ApiErrorCodes::RESOURCE_NOT_FOUND,
        'Membership not found',
        status: :not_found
      )
    end
  end

  private

  def set_account
    @account = Account.find(params[:account_id])
  end

  # Creates the user with a random password if they don't exist, and triggers a
  # password-reset email so they can set their own. Returns [user, newly_created].
  def find_or_invite_user(email)
    user = User.from_email(email)
    return [user, false] if user

    name = params[:name].presence || email.split('@').first
    user = User.new(
      email:                 email,
      name:                  name,
      password:              SecureRandom.urlsafe_base64(20) + 'A1!',
      provider:              'email',
      uid:                   email,
      confirmed_at:          Time.current,
      availability:          :online,
      mfa_method:            :disabled,
      type:                  'User'
    )

    unless user.save
      render_unprocessable_entity(user.errors)
      return [nil, false]
    end

    begin
      user.send_reset_password_instructions
    rescue StandardError => e
      Rails.logger.warn "[ADMIN] invite email failed for #{email}: #{e.message}"
    end

    [user, true]
  end

  def validation_error(message)
    error_response(
      ApiErrorCodes::VALIDATION_ERROR,
      message,
      status: :unprocessable_entity
    )
  end

  def serialize(user_role)
    {
      id:         user_role.id,
      account_id: user_role.account_id,
      user: {
        id:    user_role.user.id,
        name:  user_role.user.name,
        email: user_role.user.email
      },
      role: {
        id:   user_role.role.id,
        key:  user_role.role.key,
        name: user_role.role.name
      },
      granted_by_id: user_role.granted_by_id,
      granted_at:    user_role.granted_at
    }
  end
end
