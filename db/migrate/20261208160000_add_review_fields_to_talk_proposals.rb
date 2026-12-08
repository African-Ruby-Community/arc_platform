# frozen_string_literal: true

# Reviewer decision note, and a link from accepted proposals to the event's speakers
class AddReviewFieldsToTalkProposals < ActiveRecord::Migration[8.1]
  def change
    add_column :talk_proposals, :decision_note, :text

    add_reference :speakers, :talk_proposal, foreign_key: { on_delete: :nullify }, index: { unique: true }
    add_reference :speakers, :user, foreign_key: { on_delete: :nullify }
  end
end
