# frozen_string_literal: true

# How organizers reach speakers: a contact email (required) and an optional
# WhatsApp number. Visible to reviewers and the speaker only.
class AddContactDetailsToTalkProposals < ActiveRecord::Migration[8.1]
  def up
    change_table :talk_proposals, bulk: true do |t|
      t.string :contact_email
      t.string :whatsapp_number
    end

    # Existing proposals: the speaker's account email
    execute <<~SQL.squish
      UPDATE talk_proposals SET contact_email = users.email
      FROM users WHERE users.id = talk_proposals.user_id
    SQL
    change_column_null :talk_proposals, :contact_email, false
  end

  def down
    change_table :talk_proposals, bulk: true do |t|
      t.remove :contact_email, :whatsapp_number
    end
  end
end
