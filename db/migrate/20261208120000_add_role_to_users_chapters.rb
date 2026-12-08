# frozen_string_literal: true

class AddRoleToUsersChapters < ActiveRecord::Migration[8.1]
  def change
    add_column :users_chapters, :role, :integer, null: false, default: 0
    add_index :users_chapters, %i[user_id role]
    # Covered by the (user_id, role) index
    remove_index :users_chapters, column: :user_id
  end
end
