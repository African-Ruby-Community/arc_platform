# frozen_string_literal: true

# One membership per user per chapter. Existing duplicates are merged first,
# keeping the oldest row and the strongest role / main flag of the group.
class AddUniqueIndexToUsersChapters < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE users_chapters keeper
      SET role = dup.max_role, main_chapter = dup.any_main
      FROM (
        SELECT user_id, chapter_id, MIN(id) AS keep_id, MAX(role) AS max_role, BOOL_OR(main_chapter) AS any_main
        FROM users_chapters
        GROUP BY user_id, chapter_id
        HAVING COUNT(*) > 1
      ) dup
      WHERE keeper.id = dup.keep_id
    SQL

    execute <<~SQL.squish
      DELETE FROM users_chapters a
      USING users_chapters b
      WHERE a.user_id = b.user_id AND a.chapter_id = b.chapter_id AND a.id > b.id
    SQL

    add_index :users_chapters, %i[user_id chapter_id], unique: true
  end

  def down
    remove_index :users_chapters, %i[user_id chapter_id]
  end
end
