# frozen_string_literal: true

# Tickets sold on ticketing.rubycommunity.africa (issue #234). One person can
# hold several for the same event. No payment details, ever.
class CreateEventTickets < ActiveRecord::Migration[8.1]
  def change
    create_table :event_tickets do |t|
      t.references :event, null: false, foreign_key: true, index: false
      # Empty when a ticket's cancellation arrives before the ticket itself
      t.references :event_registration, foreign_key: true
      t.string :ticketing_ticket_id # empty when it came from a CSV file, which doesn't have it
      t.string :ticketing_order_id
      t.string :tier
      t.datetime :occurred_at # of the newest change applied: older ones are ignored
      t.datetime :cancelled_at
      t.timestamps
      t.index %i[event_id ticketing_ticket_id], unique: true
    end

    # Webhook deliveries already accepted, so repeats are ignored
    create_table :ticketing_deliveries do |t|
      t.uuid :delivery_id, null: false, index: { unique: true }
      t.datetime :created_at, null: false, index: true
    end

    add_column :events, :ticketing_tested_at, :datetime
  end
end
