# frozen_string_literal: true

# Confirming a guest registration now links it to the account with the same
# email. This does it for the ones confirmed before.
class LinkConfirmedRegistrationsToAccounts < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE event_registrations SET user_id = users.id
      FROM users
      WHERE event_registrations.user_id IS NULL
        AND event_registrations.confirmed_at IS NOT NULL
        AND event_registrations.email = users.email
        AND users.confirmed_at IS NOT NULL
    SQL
  end

  def down; end
end
