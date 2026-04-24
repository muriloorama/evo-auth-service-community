## Super-admin user management.
# Lists every user on the platform (with optional email/name search), creates
# new standalone users, and grants/revokes the global super_admin role.
# Inviting a user to a specific workspace is still done via the
# /accounts/:id/memberships endpoints — this controller is for user identities
# themselves, separated from any account membership.
class Api::V1::Admin::UsersController < Api::V1::Admin::BaseController
  before_action :set_user, only: %i[show update destroy grant_super_admin revoke_super_admin]

  def index
    scope = User.all

    if params[:search].present?
      term = "%#{params[:search].strip.downcase}%"
      scope = scope.where('LOWER(email) LIKE :t OR LOWER(name) LIKE :t', t: term)
    end

    @users = scope.order(created_at: :desc).limit(50)

    success_response(
      data: { users: @users.map { |u| serialize(u) } },
      message: 'Users retrieved'
    )
  end

  def show
    success_response(data: { user: serialize(@user) }, message: 'User retrieved')
  end

  def create
    email = params[:email]&.strip&.downcase
    name  = params[:name].presence || (email && email.split('@').first)
    return validation_error('email is required') if email.blank?

    if User.from_email(email)
      return error_response(
        ApiErrorCodes::RESOURCE_ALREADY_EXISTS,
        'A user with this email already exists',
        status: :conflict
      )
    end

    send_invite     = ActiveModel::Type::Boolean.new.cast(params[:send_invite])
    temp_password   = generate_friendly_password

    user = User.new(
      email:        email,
      name:         name,
      password:     temp_password,
      provider:     'email',
      uid:          email,
      confirmed_at: Time.current,
      availability: :online,
      mfa_method:   :disabled,
      type:         'User'
    )

    unless user.save
      return render_unprocessable_entity(user.errors)
    end

    if ActiveModel::Type::Boolean.new.cast(params[:super_admin])
      grant_role(user, 'super_admin')
    end

    if send_invite
      begin
        user.send_reset_password_instructions
      rescue StandardError => e
        Rails.logger.warn "[ADMIN] invite email failed for #{email}: #{e.message}"
      end
    end

    payload = { user: serialize(user) }
    # Return the temporary password so the super-admin can hand it to the new
    # user out-of-band (Slack/WhatsApp/etc) when no invite email was sent.
    # Always returning it (even when invited) gives the operator a fallback
    # in case the email never arrives.
    payload[:temporary_password] = temp_password

    success_response(
      data:    payload,
      message: send_invite ? 'User created and invitation email sent' : 'User created',
      status:  :created
    )
  end

  # Update name only — email changes are out of scope for now (would need
  # confirmation flow). Use grant/revoke endpoints for role changes.
  def update
    if @user.update(name: params[:name].presence || @user.name)
      success_response(data: { user: serialize(@user) }, message: 'User updated')
    else
      render_unprocessable_entity(@user.errors)
    end
  end

  def destroy
    if @user == current_user
      return error_response(ApiErrorCodes::FORBIDDEN, 'You cannot delete your own user', status: :forbidden)
    end
    @user.destroy
    success_response(data: {}, message: 'User deleted')
  end

  def grant_super_admin
    grant_role(@user, 'super_admin')
    success_response(data: { user: serialize(@user.reload) }, message: 'super_admin granted')
  end

  def revoke_super_admin
    if @user == current_user
      return error_response(ApiErrorCodes::FORBIDDEN, 'You cannot revoke your own super_admin role', status: :forbidden)
    end
    role = Role.find_by(key: 'super_admin')
    UserRole.remove_role_from_user(@user, role) if role
    success_response(data: { user: serialize(@user.reload) }, message: 'super_admin revoked')
  end

  private

  def set_user
    @user = User.find(params[:id])
  end

  def grant_role(user, role_key)
    role = Role.find_by!(key: role_key)
    UserRole.assign_role_to_user(user, role, current_user)
  end

  # Builds a 10-char password that satisfies the User#password_complexity
  # validation (lower+upper+digit+special) and is short/typeable enough to
  # share over chat. Avoids ambiguous chars (0/O/1/l).
  def generate_friendly_password
    lower   = ('a'..'z').to_a - %w[l o]
    upper   = ('A'..'Z').to_a - %w[I O]
    digit   = ('2'..'9').to_a
    special = %w[! @ # $ % &]

    parts = [
      lower.sample(3),
      upper.sample(2),
      digit.sample(3),
      special.sample(2)
    ].flatten

    parts.shuffle.join
  end

  def serialize(user)
    {
      id:           user.id,
      email:        user.email,
      name:         user.name,
      super_admin:  user.super_admin?,
      account_count: user.user_roles.where.not(account_id: nil).distinct.count(:account_id),
      confirmed:    user.confirmed_at.present?,
      created_at:   user.created_at,
      last_sign_in_at: user.last_sign_in_at
    }
  end
end
