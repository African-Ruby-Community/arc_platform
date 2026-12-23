# frozen_string_literal: true

# Guests get one "create your account" email after the event (issue #233, phase
# 4), in the language they registered in, before their details are deleted.
class AddAccountInvitesToEventRegistrations < ActiveRecord::Migration[8.1]
  def change
    change_table :event_registrations, bulk: true do |t|
      t.datetime :account_invited_at
      t.string :locale
    end
  end
end
