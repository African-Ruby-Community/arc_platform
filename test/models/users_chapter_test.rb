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
#  index_users_chapters_on_chapter_id              (chapter_id)
#  index_users_chapters_on_user_id_and_chapter_id  (user_id,chapter_id) UNIQUE
#  index_users_chapters_on_user_id     (user_id)
#  index_users_chapters_on_user_id_and_role  (user_id,role)
#
# Foreign Keys
#
#  fk_rails_...  (chapter_id => chapters.id)
#  fk_rails_...  (user_id => users.id)
#
require 'test_helper'

class UsersChapterTest < ActiveSupport::TestCase
  test 'a user can join a chapter only once' do
    duplicate = UsersChapter.new(user: users(:member), chapter: chapters(:one))

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:chapter_id], 'has already been taken'
  end

  test 'database rejects duplicate memberships' do
    assert_raises(ActiveRecord::RecordNotUnique) do
      UsersChapter.insert_all!([{ user_id: users(:member).id, chapter_id: chapters(:one).id, # rubocop:disable Rails/SkipsModelValidations
                                  created_at: Time.current, updated_at: Time.current }])
    end
  end

  test 'make_main! leaves exactly one main chapter' do
    user = users(:member)
    one = user.users_chapters.find_by!(chapter: chapters(:one))
    two = user.users_chapters.find_by!(chapter: chapters(:two))

    one.make_main!
    two.make_main!

    assert_equal [two.id], user.users_chapters.main.pluck(:id)
    assert_equal chapters(:two), user.reload.main_chapter
  end

  test 'database allows only one main chapter per user' do
    user = users(:member)
    user.users_chapters.update_all(main_chapter: false) # rubocop:disable Rails/SkipsModelValidations
    user.users_chapters.first.update_column(:main_chapter, true) # rubocop:disable Rails/SkipsModelValidations

    assert_raises(ActiveRecord::RecordNotUnique) do
      user.users_chapters.last.update_column(:main_chapter, true) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
