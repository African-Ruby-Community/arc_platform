# frozen_string_literal: true

# Someone registered on this site before they bought a ticket keeps that
# registration if the ticket is refunded
class AddFreeRegistrationToEventRegistrations < ActiveRecord::Migration[8.1]
  def change
    add_column :event_registrations, :free_registration, :boolean, null: false, default: false
  end
end
