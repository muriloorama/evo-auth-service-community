## CRUD of accounts (tenants) scoped to the super-admin surface.
# Lives under /api/v1/admin/accounts. Platform operator endpoint — does NOT
# honor `Current.account_id` scoping because super-admin operates across all
# tenants. Each action logs to the admin audit trail via the base controller.
class Api::V1::Admin::AccountsController < Api::V1::Admin::BaseController
  before_action :set_account, only: %i[show update destroy]

  def index
    @accounts = Account.order(created_at: :desc)
    success_response(
      data: { accounts: @accounts.map { |a| serialize(a) } },
      message: 'Accounts retrieved successfully'
    )
  end

  def show
    success_response(data: { account: serialize(@account) }, message: 'Account retrieved')
  end

  def create
    account = Account.new(account_params)
    if account.save
      success_response(
        data: { account: serialize(account) },
        message: 'Account created successfully',
        status: :created
      )
    else
      render_unprocessable_entity(account.errors)
    end
  end

  def update
    if @account.update(account_params)
      success_response(data: { account: serialize(@account) }, message: 'Account updated')
    else
      render_unprocessable_entity(@account.errors)
    end
  end

  # Destroy cascades to user_roles scoped to this account (FK on_delete: :cascade
  # was set in the AddAccountIdToUserRoles migration) and to all data rows in
  # CRM tables (same cascade in the AddAccountIdToDataTables migration).
  # This is destructive — callers should confirm.
  def destroy
    @account.destroy
    success_response(data: {}, message: 'Account deleted')
  end

  private

  def set_account
    @account = Account.find(params[:id])
  end

  # `features` carries nested hashes (`features.*`, `ai.*`, `channels.*`)
  # and `settings` carries `limits.*`. Strong params with `key: {}` only
  # permits scalars at the top level — for arbitrarily deep JSONB blobs we
  # whitelist the named branches and drop the rest. Returns a plain Hash so
  # `account.update(...)` accepts it without a "ForbiddenAttributesError".
  def account_params
    base = params.require(:account).permit(:name, :slug, :domain, :support_email,
                                           :locale, :status, custom_attributes: {}).to_h
    src = params[:account] || ActionController::Parameters.new

    if src[:features].present?
      raw = src[:features].respond_to?(:to_unsafe_h) ? src[:features].to_unsafe_h : src[:features]
      base['features'] = raw.deep_stringify_keys.slice('features', 'ai', 'channels')
    end

    if src[:settings].present?
      raw = src[:settings].respond_to?(:to_unsafe_h) ? src[:settings].to_unsafe_h : src[:settings]
      base['settings'] = raw.deep_stringify_keys.slice('limits')
    end

    base
  end

  def serialize(account)
    {
      id:                account.id,
      number:            account.number,
      name:              account.name,
      slug:              account.slug,
      domain:            account.domain,
      support_email:     account.support_email,
      locale:            account.locale,
      status:            account.status,
      features:          account.features,
      settings:          account.settings,
      custom_attributes: account.custom_attributes,
      # Defaults + overrides mergados — usado pela UI super-admin pra
      # pré-popular os toggles mesmo quando a Account ainda não foi tocada.
      feature_snapshot:  AccountFeatureGate.snapshot(account),
      member_count:      account.user_roles.count,
      created_at:        account.created_at,
      updated_at:        account.updated_at
    }
  end
end
