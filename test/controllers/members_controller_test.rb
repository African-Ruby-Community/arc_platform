# frozen_string_literal: true

require 'test_helper'

class MembersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @public_member = users(:member)          # profile_public: true
    @private_member = users(:chapter_admin)  # profile_public: false
    @org_admin = users(:organization_admin)  # profile_public: false
  end

  test 'guests are sent to sign in for any profile' do
    [@public_member, @private_member].each do |member|
      get member_path(member.profile_slug)
      assert_redirected_to new_user_session_path
    end
  end

  test 'signed-in members see public profiles' do
    sign_in @private_member
    get member_path(@public_member.profile_slug)

    assert_response :success
    assert_select 'h1', text: @public_member.name
    assert_select '#private-profile-notice', count: 0
  end

  test 'signed-in members get 404 for private profiles' do
    sign_in @public_member
    get member_path(@private_member.profile_slug)

    assert_response :not_found
  end

  test 'unknown profiles are 404' do
    sign_in @public_member
    get member_path('no-such-member')

    assert_response :not_found
  end

  test 'members always see their own profile, with a notice when it is private' do
    sign_in @private_member
    get member_path(@private_member.profile_slug)

    assert_response :success
    assert_select '#private-profile-notice', text: /only you can see it/
  end

  test 'organization admins see private profiles' do
    sign_in @org_admin
    get member_path(@private_member.profile_slug)

    assert_response :success
    assert_select '#private-profile-notice', text: /organization admin/
  end

  test 'profiles show chapters, accepted talks and projects but never email or phone' do
    @public_member.update!(bio: 'Rubyist in Nairobi.')
    talk = create_proposal(event: open_cfp_event, user: @public_member, title: 'Hotwire at scale')
    talk.decide!('accepted')
    hidden = create_proposal(event: open_cfp_event, user: @public_member, title: 'Rejected idea')
    hidden.decide!('rejected')
    project = projects(:one).tap { |p| p.add_contributor(@public_member) }

    sign_in @org_admin
    get member_path(@public_member.profile_slug)

    assert_select '#member-bio', text: 'Rubyist in Nairobi.'
    assert_select '#member-chapters a[href=?]', chapter_path(chapters(:one))
    assert_select '#member-talks', text: /#{Regexp.escape(talk.title)}/
    assert_select '#member-projects a', text: project.name
    assert_not_includes response.body, hidden.title
    assert_not_includes response.body, @public_member.email
    assert_not_includes response.body, @public_member.phone_number
  end

  test 'profiles are not indexed by search engines' do
    sign_in @public_member
    get member_path(@public_member.profile_slug)

    assert_select 'meta[name=robots][content=?]', 'noindex, nofollow'
    get sitemap_path
    assert_not_includes response.body, '/members/'
  end

  test 'names link to profiles only when the viewer may see them' do
    UsersChapter.find_by!(chapter: chapters(:one), user: @public_member).update!(organizer: true)

    get chapter_path(chapters(:one))
    assert_select '#chapter-organizers a[href^="/members/"]', count: 0 # guests: plain names

    sign_in @org_admin
    get chapter_path(chapters(:one))
    assert_select '#chapter-organizers a[href=?]', member_path(@public_member.profile_slug)
    assert_select '#chapter-organizers a[href=?]', member_path(@private_member.profile_slug) # admin sees all

    sign_in @public_member
    get chapter_path(chapters(:one))
    assert_select '#chapter-organizers a[href=?]', member_path(@public_member.profile_slug)
    assert_select '#chapter-organizers a[href=?]', member_path(@private_member.profile_slug), count: 0
    assert_select '#chapter-organizers p', text: @private_member.name
  end

  test 'members make their profile public and edit their bio without a password' do
    sign_in @private_member
    get edit_user_registration_path
    assert_select 'input[type=checkbox][name=?]', 'user[profile_public]'
    assert_select 'textarea[name=?]', 'user[bio]'
    assert_select 'a[href=?]', member_path(@private_member.profile_slug)

    put user_registration_path, params: { user: { profile_public: '1', bio: 'Organizer in Kigali.' } }

    @private_member.reload
    assert @private_member.profile_public?
    assert_equal 'Organizer in Kigali.', @private_member.bio

    sign_in @public_member
    get member_path(@private_member.profile_slug)
    assert_response :success
  end

  test 'the navbar links to your own profile' do
    sign_in @private_member
    get root_path

    assert_select 'a[href=?]', member_path(@private_member.profile_slug), minimum: 1
  end
end
