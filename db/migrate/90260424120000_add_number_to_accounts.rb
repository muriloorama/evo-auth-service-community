# frozen_string_literal: true

# Adds a sequential `number` (1, 2, 3, ...) to accounts — the Chatwoot-style
# display identifier surfaced in URLs like /app/accounts/7/conversations/42.
# The UUID `id` remains the primary key used in all FKs; `number` is purely
# presentational. A PostgreSQL sequence guarantees uniqueness under concurrent
# account creation without the application having to lock the table.
class AddNumberToAccounts < ActiveRecord::Migration[7.1]
  def up
    execute(<<~SQL)
      CREATE SEQUENCE IF NOT EXISTS accounts_number_seq
        START WITH 1
        INCREMENT BY 1
        NO MINVALUE
        NO MAXVALUE
        CACHE 1;
    SQL

    add_column :accounts, :number, :integer

    # Backfill existing rows in chronological order so account #1 is the oldest.
    execute(<<~SQL)
      WITH ordered AS (
        SELECT id, ROW_NUMBER() OVER (ORDER BY created_at ASC, id ASC) AS n
        FROM accounts
      )
      UPDATE accounts
      SET number = ordered.n
      FROM ordered
      WHERE accounts.id = ordered.id;
    SQL

    # Advance the sequence past the highest backfilled value so future inserts
    # don't collide with existing rows.
    execute(<<~SQL)
      SELECT setval(
        'accounts_number_seq',
        COALESCE((SELECT MAX(number) FROM accounts), 0) + 1,
        false
      );
    SQL

    change_column_default :accounts, :number, from: nil, to: -> { "nextval('accounts_number_seq')" }
    change_column_null :accounts, :number, false
    add_index :accounts, :number, unique: true

    execute("ALTER SEQUENCE accounts_number_seq OWNED BY accounts.number;")
  end

  def down
    remove_index :accounts, :number
    remove_column :accounts, :number
    execute("DROP SEQUENCE IF EXISTS accounts_number_seq;")
  end
end
