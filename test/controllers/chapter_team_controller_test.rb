# frozen_string_literal: true

require 'test_helper'

class ChapterTeamControllerTest < ActionDispatch::IntegrationTest
  setup do
    @chapter = chapters(:one)
    @member = users_chapters(:one) # users(:member), chapter one
    @chapter_admin = users_chapters(:chapter_one_admin) # users(:chapter_admin): admin and organizer of chapter one
    @org_admin = users(:organization_admin)
  end

  test 'guests are sent to sign in' do
    get chapter_team_members_url(@chapter)
    assert_redirected_to new_user_session_url
  end

  test 'regular members and admins of other chapters cannot manage the team' do
    sign_in users(:member)
    get chapter_team_members_url(@chapter)
    assert_redirected_to root_url
    patch chapter_team_member_url(@chapter, @member, organizer: true)
    assert_not @member.reload.organizer?

    sign_in users(:chapter_admin) # member, not admin, of chapter two
    get chapter_team_members_url(chapters(:two))
    assert_redirected_to root_url
  end

  test 'chapter admins mark organizers' do
    sign_in users(:chapter_admin)

    get chapter_team_members_url(@chapter)
    assert_response :success
    assert_select "##{dom_id(@member)}" do
      assert_select 'button', text: 'Mark as organizer'
      assert_select 'button', text: 'Make admin', count: 0
    end

    assert_no_difference -> { User.count + UsersChapter.count } do
      patch chapter_team_member_url(@chapter, @member, organizer: true)
    end
    assert_redirected_to chapter_team_members_url(@chapter)
    assert @member.reload.organizer?
    assert @member.role_member?, 'an organizer gets no admin rights'
    assert_includes @chapter.organizers, users(:member)

    patch chapter_team_member_url(@chapter, @member, organizer: false)
    assert_not @member.reload.organizer?
  end

  test 'chapter admins cannot make or remove admins, nor see member emails' do
    sign_in users(:chapter_admin)

    patch chapter_team_member_url(@chapter, @member, admin: true)
    assert_redirected_to root_url
    assert @member.reload.role_member?

    patch chapter_team_member_url(@chapter, @chapter_admin, admin: false)
    assert @chapter_admin.reload.role_admin?

    get chapter_team_members_url(@chapter)
    assert_no_match users(:member).email, response.body
    get chapter_team_members_url(@chapter, q: users(:member).email)
    assert_select "##{dom_id(@member)}", count: 0, message: 'no searching by email'
  end

  test 'organization admins make and remove admins, independently of organizer' do
    sign_in @org_admin

    get chapter_team_members_url(@chapter, q: users(:member).email.upcase)
    assert_select "##{dom_id(@member)}" do
      assert_select 'p', text: users(:member).email
      assert_select 'button', text: 'Make admin'
    end

    patch chapter_team_member_url(@chapter, @member, admin: true)
    assert @member.reload.role_admin?
    assert_not @member.organizer?, 'an admin is not listed as an organizer unless marked'
    assert_includes users(:member).administered_chapter_ids, @chapter.id

    patch chapter_team_member_url(@chapter, @chapter_admin, admin: false)
    @chapter_admin.reload
    assert @chapter_admin.role_member?
    assert @chapter_admin.organizer?, 'still listed as an organizer'
  end

  test 'only members of this chapter can be changed' do
    sign_in @org_admin
    other_chapter_membership = users_chapters(:two)

    patch chapter_team_member_url(@chapter, other_chapter_membership, organizer: true)

    assert_response :not_found
    assert_not other_chapter_membership.reload.organizer?
  end

  test 'the chapter page links to the team for its admins and organization admins' do
    get chapter_url(@chapter)
    assert_select '#manage-team', count: 0

    sign_in users(:member)
    get chapter_url(@chapter)
    assert_select '#manage-team', count: 0

    sign_in users(:chapter_admin)
    get chapter_url(@chapter)
    assert_select '#manage-team[href=?]', chapter_team_members_path(@chapter)
    get chapter_url(chapters(:two))
    assert_select '#manage-team', count: 0

    sign_in @org_admin
    get chapter_url(chapters(:two))
    assert_select '#manage-team'
  end

  test 'a change that names neither organizer nor admin is rejected' do
    sign_in @chapter_admin.user
    patch chapter_team_member_url(@chapter, @member)

    assert_response :bad_request
    assert_not @member.reload.organizer?
  end
end
