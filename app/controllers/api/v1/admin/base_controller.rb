## Base controller for the super-admin surface.
# Every endpoint under /api/v1/admin/* requires the authenticated user to hold
# the `super_admin` global role. Regular account_owner/admin/agent users get a
# 403 here — they manage their own account, not the platform.
class Api::V1::Admin::BaseController < Api::V1::BaseController
  before_action :require_super_admin!
  around_action :log_admin_access

  private

  def require_super_admin!
    return if current_user&.super_admin?

    error_response(
      ApiErrorCodes::FORBIDDEN,
      'Super admin privileges required',
      status: :forbidden
    )
  end

  # Thin audit trail: logs who hit which admin endpoint. Full audit_logs table
  # lives in a follow-up task — this keeps a breadcrumb in app logs meanwhile.
  def log_admin_access
    started_at = Time.current
    yield
  ensure
    Rails.logger.info(
      "[ADMIN AUDIT] user=#{current_user&.id} email=#{current_user&.email} " \
      "action=#{controller_name}##{action_name} params=#{filtered_params_for_log} " \
      "status=#{response&.status} duration_ms=#{((Time.current - started_at) * 1000).round(1)}"
    )
  end

  def filtered_params_for_log
    params.except(:controller, :action, :password, :password_confirmation).to_unsafe_h
  rescue StandardError
    {}
  end
end
