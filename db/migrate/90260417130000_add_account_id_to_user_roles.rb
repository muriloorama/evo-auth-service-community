# frozen_string_literal: true

class AddAccountIdToUserRoles < ActiveRecord::Migration[7.1]
  def change
    # Nullable because global roles (type=user, e.g. super_admin, account_owner)
    # are not scoped to any account. Account-scoped roles must have account_id set.
    add_reference :user_roles, :account, type: :uuid, null: true, foreign_key: { on_delete: :cascade }

    remove_index :user_roles, name: :index_user_roles_unique

    # Account-scoped uniqueness: a user cannot have the same role twice in the same account.
    # Does NOT cover global roles because PG treats NULLs as distinct in unique indexes.
    add_index :user_roles, %i[user_id role_id account_id], unique: true, name: :index_user_roles_unique

    # Partial index covering the global-role case (one global role per user+role).
    add_index :user_roles, %i[user_id role_id], unique: true, where: 'account_id IS NULL',
              name: :index_user_roles_unique_global
  end
end
