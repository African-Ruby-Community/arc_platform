# frozen_string_literal: true

# Organizers (the people who run a chapter on the ground, listed on its page)
# are now separate from chapter admins (who maintain it on the platform).
# Existing admins were the listed organizers, so they keep that.
class AddOrganizerToUsersChapters < ActiveRecord::Migration[8.1]
  def up
    add_column :users_chapters, :organizer, :boolean, default: false, null: false
    add_index :users_chapters, :chapter_id, where: 'organizer', name: 'index_users_chapters_organizers'
    # role is an enum (member: 0, admin: 1); look the value up rather than rely on it
    execute "UPDATE users_chapters SET organizer = TRUE WHERE role = #{Integer(UsersChapter.roles.fetch('admin'))}"
  end

  def down
    remove_index :users_chapters, name: 'index_users_chapters_organizers'
    remove_column :users_chapters, :organizer
  end
end
