# The AgentBuilder class is responsible for creating a new agent (user) and assigning their role.
class AgentBuilder
  # When admin doesn't provide a password, we auto-generate a short friendly one
  # and expose it via `generated_password` so the caller can show it once to the
  # admin to hand off out-of-band.
  attr_reader :generated_password

  pattr_initialize [:email, :password, { name: '' }, :inviter, { role: :agent }, { availability: :offline }]

  # Creates a user and assigns their role in a transaction.
  # @return [User] the created or found user.
  def perform
    ActiveRecord::Base.transaction do
      @user = find_or_create_user
      assign_role
    end
    @user
  end

  private

  def find_or_create_user
    user = User.from_email(email)
    return user if user

    final_password = if password.present?
                       password
                     else
                       @generated_password = generate_friendly_password
                       @generated_password
                     end

    User.create!(
      email: email,
      name: name,
      password: final_password,
      confirmed_at: Time.current
    )
  end

  def generate_friendly_password
    lower   = ('a'..'z').to_a - %w[l o]
    upper   = ('A'..'Z').to_a - %w[I O]
    digit   = ('2'..'9').to_a
    special = %w[! @ # $ % &]

    [lower.sample(3), upper.sample(2), digit.sample(3), special.sample(2)]
      .flatten.shuffle.join
  end

  def assign_role
    system_role = Role.find_by!(key: role)

    existing = @user.user_roles.joins(:role).where(roles: { system: false })
    existing.destroy_all if existing.exists?

    UserRole.assign_role_to_user(@user, system_role, inviter)
  end
end
