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

  def account_params
    params.require(:account).permit(:name, :slug, :domain, :support_email,
                                    :locale, :status,
                                    settings: {}, custom_attributes: {}, features: {})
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
      member_count:      account.user_roles.count,
      created_at:        account.created_at,
      updated_at:        account.updated_at
    }
  end
end
