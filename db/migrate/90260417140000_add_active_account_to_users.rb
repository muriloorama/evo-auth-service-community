# frozen_string_literal: true

class AddActiveAccountToUsers < ActiveRecord::Migration[7.1]
  def change
    # Tracks which account the user currently has "opened" in the UI.
    # Nullable: bootstrap users before selecting an account, or super_admins
    # who may operate cross-account from the admin panel.
    # on_delete: :nullify so deleting an account doesn't orphan the user.
    add_reference :users, :active_account, type: :uuid, null: true,
                  foreign_key: { to_table: :accounts, on_delete: :nullify }
  end
end
