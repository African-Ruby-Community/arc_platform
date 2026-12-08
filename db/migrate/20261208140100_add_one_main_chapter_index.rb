# frozen_string_literal: true

# At most one main chapter per user, enforced by the database. Users with
# several main chapters keep their oldest one as main.
class AddOneMainChapterIndex < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE users_chapters SET main_chapter = false
      WHERE main_chapter AND id NOT IN (
        SELECT MIN(id) FROM users_chapters WHERE main_chapter GROUP BY user_id
      )
    SQL
    add_index :users_chapters, :user_id, unique: true, where: 'main_chapter',
                                         name: 'index_users_chapters_one_main_per_user'
  end

  def down
    remove_index :users_chapters, name: 'index_users_chapters_one_main_per_user'
  end
end
