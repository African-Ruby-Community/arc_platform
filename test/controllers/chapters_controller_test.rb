# frozen_string_literal: true

require 'test_helper'

class ChaptersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @chapter = chapters(:one)
    @country = countries(:one)
  end

  test 'should get index' do
    get chapters_url
    assert_response :success
  end

  test 'should show chapter' do
    get chapter_url(@chapter)
    assert_response :success
  end

  test 'chapter page lists only chapter admins as organizers' do
    get chapter_url(@chapter)

    assert_select '#chapter-organizers' do
      assert_select 'p', text: users(:chapter_admin).name
      assert_select 'p', text: users(:member).name, count: 0
    end
  end

  test 'chapter page says organizers are coming when the chapter has no admins' do
    get chapter_url(chapters(:two))

    assert_select '#chapter-organizers', count: 0
    assert_includes response.body, I18n.t('chapters.show.no_organizers')
  end

  test 'chapter pages never show member emails or phone numbers to guests' do
    assert_no_member_contact_details
  end

  test 'chapter pages never show member emails or phone numbers to signed in users' do
    sign_in users(:member)
    assert_no_member_contact_details(viewer: users(:member))
  end

  private

  # The navbar shows signed-in users their own email, so only other members count
  def assert_no_member_contact_details(viewer: nil)
    [chapters_url, chapters_url(country: @chapter.country_id), chapter_url(@chapter), chapter_url(chapters(:two))]
      .each do |url|
      get url
      assert_response :success

      User.where.not(id: viewer&.id).find_each do |user|
        assert_not_includes response.body, user.email, "#{url} exposes #{user.email}"
        assert_not_includes response.body, Digest::MD5.hexdigest(user.email.downcase), "#{url} exposes an email hash"
        assert_not_includes response.body, user.phone_number, "#{url} exposes a phone number" if user.phone_number
      end
    end
  end
end
