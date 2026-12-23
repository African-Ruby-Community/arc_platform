# frozen_string_literal: true

# Guests' details are deleted a few weeks after the event (issue #233, phase
# 4). The row stays, without a name or email, so organizers keep their counts.
class AllowAnonymizedEventRegistrations < ActiveRecord::Migration[8.1]
  def change
    add_column :event_registrations, :anonymized_at, :datetime
    change_column_null :event_registrations, :name, true
    change_column_null :event_registrations, :email, true
    add_check_constraint :event_registrations,
                         'anonymized_at IS NOT NULL OR (name IS NOT NULL AND email IS NOT NULL)',
                         name: 'event_registrations_details_unless_anonymized'
  end
end
