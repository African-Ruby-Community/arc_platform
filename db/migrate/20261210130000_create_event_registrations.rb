# frozen_string_literal: true

# Attendee registration for events (issue #233, phase 1): organizers turn it
# on per event; anyone can register with a name and email, no account needed.
# Guests confirm their email address before the registration counts.
class CreateEventRegistrations < ActiveRecord::Migration[8.1]
  def change
    change_table :events, bulk: true do |t|
      t.boolean :registration_enabled, default: false, null: false
      t.datetime :registration_opens_at
      t.datetime :registration_closes_at
      t.integer :registration_capacity
      t.text :registration_intro
    end

    create_table :event_registrations do |t|
      t.references :event, null: false, foreign_key: true
      t.references :user, foreign_key: true # set when a signed-in member registers
      t.string :name, null: false
      t.string :email, null: false
      t.string :status, null: false, default: 'pending' # pending until the email is confirmed
      t.datetime :consented_at, null: false
      t.datetime :confirmed_at # when the email address was confirmed
      t.boolean :future_events_opt_in, null: false, default: false
      t.datetime :cancelled_at
      t.timestamps
    end
    add_index :event_registrations, %i[event_id email], unique: true
    add_index :event_registrations, %i[event_id status]
  end
end
