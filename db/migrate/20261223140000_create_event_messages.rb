# frozen_string_literal: true

# Practical messages from organization admins to everyone registered for an
# event, such as a venue change (issue #233, phase 4).
class CreateEventMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :event_messages do |t|
      t.references :event, null: false, foreign_key: { on_delete: :cascade }
      t.references :sender, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :subject, null: false
      t.text :body, null: false
      t.datetime :queued_at # when the emails were queued: never queued twice
      t.integer :recipients_count, null: false, default: 0
      t.timestamps
    end
  end
end
