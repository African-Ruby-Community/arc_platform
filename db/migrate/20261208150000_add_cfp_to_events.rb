# frozen_string_literal: true

# Call-for-proposals window on events (meetups, conferences and workshops)
class AddCfpToEvents < ActiveRecord::Migration[8.1]
  def change
    change_table :events, bulk: true do |t|
      t.datetime :cfp_opens_at
      t.datetime :cfp_closes_at
      t.text :cfp_description
    end
  end
end
