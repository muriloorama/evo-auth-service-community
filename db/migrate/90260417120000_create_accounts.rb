# frozen_string_literal: true

class CreateAccounts < ActiveRecord::Migration[7.1]
  def change
    create_table :accounts, id: :uuid, default: -> { 'gen_random_uuid()' } do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :domain
      t.string :support_email
      t.string :locale, null: false, default: 'en'
      t.string :status, null: false, default: 'active'
      t.jsonb  :features, null: false, default: {}
      t.jsonb  :settings, null: false, default: {}
      t.jsonb  :custom_attributes, null: false, default: {}
      t.datetime :created_at, null: false, default: -> { 'now()' }
      t.datetime :updated_at, null: false, default: -> { 'now()' }
    end

    add_index :accounts, :slug, unique: true
    add_index :accounts, :status
  end
end
