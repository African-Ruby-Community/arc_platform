# frozen_string_literal: true

# == Schema Information
#
# Table name: users_chapters
#
#  id           :bigint           not null, primary key
#  main_chapter :boolean          default(FALSE)
#  role         :integer          default("member"), not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  chapter_id   :bigint           not null
#  user_id      :bigint           not null
#
# Indexes
#
#  index_users_chapters_on_chapter_id  (chapter_id)
#  index_users_chapters_on_user_id     (user_id)
#  index_users_chapters_on_user_id_and_role  (user_id,role)
#
# Foreign Keys
#
#  fk_rails_...  (chapter_id => chapters.id)
#  fk_rails_...  (user_id => users.id)
#
class UsersChapter < ApplicationRecord
  # Associations
  belongs_to :chapter
  belongs_to :user

  # Per-chapter role. Admins manage the chapter's events; members don't.
  enum :role, { member: 0, admin: 1 }, prefix: true, default: :member
end
