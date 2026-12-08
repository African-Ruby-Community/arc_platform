# frozen_string_literal: true

class CreateTalkProposals < ActiveRecord::Migration[8.1]
  def change
    create_table :talk_proposals do |t|
      t.references :event, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: true
      t.string :title, null: false
      t.text :abstract, null: false
      t.text :details
      t.string :format, null: false
      t.string :level, null: false
      t.text :speaker_bio, null: false
      t.string :delivery, null: false
      t.string :status, null: false, default: 'submitted'
      t.datetime :submitted_at
      t.datetime :decided_at

      t.timestamps
    end

    add_index :talk_proposals, %i[event_id status]
  end
end
