# frozen_string_literal: true

# ARC's international (African) conferences: not tied to a chapter, sold through
# an external ticketing platform with several price tiers.
class AddInternationalConferences < ActiveRecord::Migration[8.1]
  def change
    change_table :events, bulk: true do |t|
      t.boolean :international, null: false, default: false
      t.string :ticket_url
    end
    add_index :events, :international
    change_column_null :events, :chapter_id, true

    create_table :ticket_tiers do |t|
      t.references :event, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.integer :price_cents, null: false, default: 0
      t.string :currency, null: false, default: 'USD'
      t.text :description
      t.integer :position, null: false, default: 0

      t.timestamps
    end
  end
end
