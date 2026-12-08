# frozen_string_literal: true

require 'test_helper'

class MembershipsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_test_user(email: 'joiner@example.com')
    @one = chapters(:one)
    @two = chapters(:two)
  end

  test 'requires sign in' do
    get memberships_path
    assert_redirected_to new_user_session_path
  end

  test 'lists chapters and offers the ones not joined yet' do
    @user.join_chapter(@one)
    sign_in @user

    get memberships_path

    assert_response :success
    assert_select "##{ActionView::RecordIdentifier.dom_id(@one, :membership)}"
    assert_select 'select[name=chapter_id] option[value=?]', @two.id.to_s
    assert_select 'select[name=chapter_id] option[value=?]', @one.id.to_s, count: 0
  end

  test 'welcome prompt can be skipped' do
    sign_in @user
    get memberships_path(welcome: 1)
    assert_select '#pick-your-chapter a[href=?]', root_path
  end

  test 'joining without a password creates a member membership, first one is main' do
    sign_in @user

    assert_difference('UsersChapter.count', 1) do
      post memberships_path, params: { chapter_id: @one.id }
    end

    membership = @user.users_chapters.find_by!(chapter: @one)
    assert membership.role_member?
    assert membership.main_chapter?
    assert_equal @one, @user.reload.main_chapter
  end

  test 'second chapter joined is not main' do
    @user.join_chapter(@one)
    sign_in @user

    post memberships_path, params: { chapter_id: @two.id }

    assert_not @user.users_chapters.find_by!(chapter: @two).main_chapter?
    assert_equal @one, @user.reload.main_chapter
  end

  test 'joining twice does not duplicate' do
    @user.join_chapter(@one)
    sign_in @user

    assert_no_difference('UsersChapter.count') do
      post memberships_path, params: { chapter_id: @one.id }
    end
    assert_not_nil flash[:alert]
  end

  test 'joining an unknown chapter is rejected' do
    sign_in @user
    assert_no_difference('UsersChapter.count') do
      post memberships_path, params: { chapter_id: 0 }
    end
    assert_not_nil flash[:alert]
  end

  test 'joining a chapter never grants event management' do
    sign_in @user
    post memberships_path, params: { chapter_id: @one.id }

    ability = Ability.new(@user.reload)
    assert ability.cannot?(:update, events(:published_upcoming))
    assert ability.cannot?(:destroy, events(:published_upcoming))
    assert ability.cannot?(:create, Event)
  end

  test 'role param is ignored when joining' do
    sign_in @user
    post memberships_path, params: { chapter_id: @one.id, role: 'admin', users_chapter: { role: 'admin' } }
    assert @user.users_chapters.find_by!(chapter: @one).role_member?
  end

  test 'switching main chapter leaves exactly one main' do
    @user.join_chapter(@one)
    @user.join_chapter(@two)
    sign_in @user

    patch membership_path(@two.id)

    assert_redirected_to memberships_path
    assert_equal [@two.id], @user.users_chapters.main.pluck(:chapter_id)
  end

  test 'leaving the main chapter promotes the next one' do
    @user.join_chapter(@one)
    @user.join_chapter(@two)
    sign_in @user

    assert_difference('UsersChapter.count', -1) do
      delete membership_path(@one.id)
    end

    assert_equal @two, @user.reload.main_chapter
  end

  test 'cannot touch chapters the user has not joined' do
    sign_in @user
    patch membership_path(@one.id)
    assert_response :not_found
  end

  test 'chapter page shows join for guests and members' do
    get chapter_path(@one)
    assert_select 'a[href=?]', new_user_registration_path(chapter_id: @one.id), text: I18n.t('memberships.join_chapter')

    sign_in @user
    get chapter_path(@one)
    assert_select 'form[action=?]', memberships_path

    @user.join_chapter(@one)
    get chapter_path(@one)
    assert_select 'form[action=?]', membership_path(@one.id)
  end

  test 'sign up form preselects the chapter from the join link' do
    get new_user_registration_path(chapter_id: @two.id)
    assert_select 'select[name=chapter_id] option[selected][value=?]', @two.id.to_s
  end

  test 'leaving a chapter you administer warns about losing admin rights' do
    admin = users(:chapter_admin)
    sign_in admin

    get memberships_path
    admin_warning = I18n.t('memberships.leave_confirm_admin', chapter: @one.name)
    member_warning = I18n.t('memberships.leave_confirm', chapter: @two.name)
    assert_select 'form[data-turbo-confirm=?]', admin_warning
    assert_select 'form[data-turbo-confirm=?]', member_warning

    get chapter_path(@one)
    assert_select 'form[data-turbo-confirm=?]', admin_warning
  end
end
