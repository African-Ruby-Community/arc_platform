# frozen_string_literal: true

require 'application_system_test_case'

class MembershipsTest < ApplicationSystemTestCase
  setup do
    @user = create_test_user(email: 'system-joiner@example.com')
    sign_in @user
  end

  test 'join, set main and leave chapters from the profile' do
    visit memberships_path
    assert_text I18n.t('memberships.none')

    select chapters(:one).name, from: 'chapter_id'
    click_on I18n.t('memberships.join')
    assert_text I18n.t('memberships.joined', chapter: chapters(:one).name)

    select chapters(:two).name, from: 'chapter_id'
    click_on I18n.t('memberships.join')
    assert_text I18n.t('memberships.joined', chapter: chapters(:two).name)

    within "##{ActionView::RecordIdentifier.dom_id(chapters(:two), :membership)}" do
      click_on I18n.t('memberships.make_main')
    end
    assert_text I18n.t('memberships.main_set', chapter: chapters(:two).name)

    within "##{ActionView::RecordIdentifier.dom_id(chapters(:one), :membership)}" do
      accept_confirm { click_on I18n.t('memberships.leave') }
    end
    assert_text I18n.t('memberships.left', chapter: chapters(:one).name)
    assert_equal [chapters(:two)], @user.reload.chapters.to_a
  end
end
