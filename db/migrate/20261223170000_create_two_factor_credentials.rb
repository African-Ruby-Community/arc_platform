# frozen_string_literal: true

# Two-step sign-in with an authenticator app. Apart from users, so the secrets
# are never loaded or shown with them.
class CreateTwoFactorCredentials < ActiveRecord::Migration[8.1]
  def change
    create_table :two_factor_credentials do |t|
      t.references :user, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.string :otp_secret, null: false # encrypted
      t.datetime :enabled_at # empty until the first code is entered
      t.bigint :last_otp_at # time of the last code used: a code works once
      t.string :backup_codes, array: true, null: false, default: [] # digests
      t.integer :failed_attempts, null: false, default: 0
      t.datetime :blocked_until
      t.timestamps
    end
  end
end
