# frozen_string_literal: true

# Slides, recordings, repos and setup instructions for an event's attendees
# (issue #233, phase 4), and the one email telling them about it.
class CreateEventMaterials < ActiveRecord::Migration[8.1]
  def change
    create_table :event_materials do |t|
      t.references :event, null: false, foreign_key: { on_delete: :cascade }
      t.string :title, null: false
      t.string :url
      t.text :notes
      t.timestamps
    end
    add_column :events, :materials_announced_at, :datetime
    add_column :event_registrations, :materials_announced_at, :datetime
  end
end
