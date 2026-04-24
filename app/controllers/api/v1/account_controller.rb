# frozen_string_literal: true

class Api::V1::AccountController < Api::BaseController
  # NOTE: Single-account legacy endpoint. Reads/writes the first Account row.
  # Will be replaced by per-account endpoints scoped by the JWT `active_account_id`
  # once multi-account is fully wired (Fase 1.5+).
  def show
    account = Account.order(:created_at).first
    return error_response('NOT_FOUND', 'Account not configured', status: :not_found) unless account

    success_response(data: account.to_legacy_hash.merge('role' => current_user&.role_data), message: 'Account retrieved successfully')
  end

  def update
    account = Account.order(:created_at).first
    return error_response('NOT_FOUND', 'Account not configured', status: :not_found) unless account

    if account.update(account_params)
      success_response(data: account.to_legacy_hash.merge('role' => current_user&.role_data), message: 'Account updated successfully')
    else
      render_unprocessable_entity(account.errors)
    end
  end

  private

  def account_params
    params.require(:account).permit(:name, :domain, :support_email, :locale,
                                    settings: {}, custom_attributes: {})
  end
end
