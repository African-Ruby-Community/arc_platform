# frozen_string_literal: true

require 'test_helper'

module Users
  class RegistrationsControllerTest < ActionDispatch::IntegrationTest
    def setup
      @chapter = chapters(:one)
      @user_params = {
        email: 'test@example.com',
        name: 'Test User',
        password: 'password-1234',
        password_confirmation: 'password-1234'
      }
      GithubAccountVerifier.stubs(:exists?).returns(true)
      OmniAuth.config.test_mode = true
    end

    def teardown
      OmniAuth.config.test_mode = false
      OmniAuth.config.mock_auth[:github] = nil
    end

    def sign_up(params = @user_params, turnstile: true, chapter_id: @chapter.id)
      with_turnstile(success: turnstile) do
        post user_registration_path,
             params: { user: params, chapter_id: chapter_id, 'cf-turnstile-response': 'test-token' }
      end
    end

    def github_callback(info)
      # Test mode replaces env['omniauth.auth'] with mock_auth, so set it there
      OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
        provider: 'github', uid: '42', info: info, extra: { raw_info: { bio: 'x' * 5000 } }
      )
      get '/users/auth/github/callback'
    end

    # --- Sign up ---

    def test_user_can_register_with_valid_params
      assert_difference('User.count', 1) { sign_up }

      assert_redirected_to new_user_session_path
      follow_redirect!
      assert_response :success
      assert_match I18n.t('devise.registrations.signed_up_but_unconfirmed'), response.body
      # Resend confirmation link is on the post-signup screen
      assert_select 'a[href=?]', new_user_confirmation_path
    end

    def test_user_cannot_register_with_invalid_params
      assert_no_difference('User.count') { sign_up(@user_params.merge(password_confirmation: 'wrongpass')) }

      assert_response :unprocessable_content
      assert_match 'error', response.body
    end

    def test_failed_turnstile_re_renders_form_instead_of_500
      assert_no_difference('User.count') { sign_up(turnstile: false) }

      assert_response :unprocessable_content
      assert_match I18n.t('turnstile.errors.registration_failed'), response.body
      assert_select 'input[name=?][value=?]', 'user[email]', 'test@example.com'
    end

    def test_signup_form_only_has_minimal_fields
      get new_user_registration_path

      assert_response :success
      assert_select 'input[name=?]', 'user[email]'
      assert_select 'input[name=?]', 'user[name]'
      assert_select 'input[name=?]', 'user[password]'
      assert_select 'input[name=?]', 'user[password_confirmation]'
      assert_select 'input[name=?]', 'user[phone_number]', count: 0
      assert_select 'input[name=?]', 'user[github_username]', count: 0
      assert_select '[data-controller=bot-detection]', count: 0
    end

    # --- Chapter at sign up ---

    def test_chapter_select_defaults_to_choose_later_grouped_by_country
      get new_user_registration_path

      first_option = css_select('select[name=chapter_id] option').first
      assert_equal '', first_option['value']
      assert_equal I18n.t('devise.views.registrations.new.chapter_later'), first_option.text
      assert_select 'select[name=chapter_id] optgroup'
      assert_select 'select[name=chapter_id] option[selected]', count: 0
    end

    def test_signing_up_without_a_chapter_creates_no_membership
      sign_up(chapter_id: '')

      user = User.find_by!(email: 'test@example.com')
      assert_empty user.users_chapters
    end

    def test_signing_up_with_a_chapter_creates_one_main_membership
      sign_up

      memberships = User.find_by!(email: 'test@example.com').users_chapters
      assert_equal 1, memberships.count
      assert memberships.first.main_chapter?
      assert memberships.first.role_member?
      assert_equal @chapter, memberships.first.chapter
    end

    def test_profile_page_links_to_my_chapters_instead_of_a_select
      sign_in create_test_user(email: 'profile@example.com')
      get edit_user_registration_path

      assert_select 'a[href=?]', memberships_path
      assert_select 'select[name=chapter_id]', count: 0
    end

    def test_phone_and_github_username_are_ignored_at_signup
      sign_up(@user_params.merge(phone_number: '254700000000', github_username: 'octocat'))

      user = User.find_by!(email: 'test@example.com')
      assert_nil user.phone_number
      assert_nil user.github_username
    end

    # --- Invited after an event ---

    def test_invited_guest_signs_up_and_gets_their_registration_once_confirmed
      event = events(:published_upcoming)
      event.update!(registration_enabled: true)
      registration, = EventRegistration.register(event, { name: 'Amina Wanjiru', email: 'amina@example.com', consent: true })
      registration.confirm!

      get new_user_registration_path(invite_token: registration.generate_token_for(:account_invite))
      assert_select 'input[name=?][value=?]', 'user[email]', 'amina@example.com'
      assert_select 'input[name=?][value=?]', 'user[name]', 'Amina Wanjiru'

      sign_up(@user_params.merge(email: 'amina@example.com', name: 'Amina Wanjiru'))
      user = User.find_by!(email: 'amina@example.com')
      assert_nil registration.reload.user, 'typing an email proves nothing until it is confirmed'

      user.confirm
      assert_equal user, registration.reload.user
    end

    def test_an_invalid_invite_shows_the_empty_form
      get new_user_registration_path(invite_token: 'forged')

      assert_response :success
      assert_select 'input[name=?][value]', 'user[name]', count: 0
    end

    # --- GitHub with a private email ---

    def test_github_user_with_private_email_can_finish_signing_up
      assert_no_difference('User.count') do
        github_callback(email: nil, name: 'Private Person', nickname: 'private-person')
      end
      assert_redirected_to new_user_registration_url

      # Session keeps only what the form needs, with an expiry
      assert_equal %w[expires_at info provider uid], session['devise.github_data'].keys.sort

      get new_user_registration_path
      assert_response :success
      email_field = css_select('input[name="user[email]"]').first
      assert_nil email_field['readonly'], 'email must be editable when GitHub shares none'
      # No GitHub email: they choose a password, to sign in with the email they type
      assert_select 'input[name=?]', 'user[password]'

      assert_difference('User.count', 1) do
        sign_up({ email: 'private@example.com', name: 'Private Person',
                  password: 'password-1234', password_confirmation: 'password-1234' }, chapter_id: '')
      end

      user = User.find_by!(email: 'private@example.com')
      assert_equal 'private-person', user.github_username
      assert_equal %w[github 42], [user.provider, user.uid]
      assert_not user.generated_password?
      assert user.valid_password?('password-1234')
      assert_not user.confirmed?, 'a typed email still needs confirmation'
      assert_nil session['devise.github_data']
    end

    def test_github_user_with_private_email_signs_in_with_github_next_time
      github_callback(email: nil, name: 'Private Person', nickname: 'private-person')
      sign_up({ email: 'private@example.com', name: 'Private Person',
                password: 'password-1234', password_confirmation: 'password-1234' })
      User.find_by!(email: 'private@example.com').confirm
      delete destroy_user_session_path

      assert_no_difference('User.count') do
        github_callback(email: nil, name: 'Private Person', nickname: 'private-person')
      end
      assert_redirected_to root_path
      follow_redirect!
      assert_equal 'private@example.com', controller.current_user&.email
    end

    def test_github_sign_in_does_not_confirm_a_typed_email
      github_callback(email: nil, name: 'Private Person', nickname: 'private-person')
      sign_up({ email: 'private@example.com', name: 'Private Person',
                password: 'password-1234', password_confirmation: 'password-1234' })

      github_callback(email: nil, name: 'Private Person', nickname: 'private-person')
      assert_not User.find_by!(email: 'private@example.com').confirmed?
    end

    def test_github_signup_can_be_abandoned_for_email_and_password
      github_callback(email: nil, name: 'Someone Else', nickname: 'someone-else')
      get new_user_registration_path
      assert_select '#github-signup-off'
      assert_match 'someone-else', response.body

      get new_user_registration_path(github: 'off')
      assert_nil session['devise.github_data']
      assert_select '#github-signup-off', count: 0
      assert_no_match 'someone-else', response.body
    end

    def test_unfinished_github_signup_expires
      github_callback(email: nil, name: 'Someone Else', nickname: 'someone-else')

      travel 16.minutes do
        get new_user_registration_path
        assert_select '#github-signup-off', count: 0
        assert_no_match 'someone-else', response.body
        assert_nil session['devise.github_data']
      end
    end

    def test_first_time_github_user_lands_on_my_chapters
      assert_difference('User.count', 1) do
        github_callback(email: 'newgh@example.com', name: 'New GH', nickname: 'new-gh')
      end

      assert_redirected_to memberships_path(welcome: 1)
    end

    def test_returning_github_user_does_not_get_the_chapter_prompt
      user = create_test_user(email: 'back@example.com')
      user.join_chapter(@chapter)

      github_callback(email: 'back@example.com', name: 'Back', nickname: 'back-gh')

      assert_response :redirect
      assert_not_equal memberships_path(welcome: 1), URI(response.location).request_uri
    end

    # --- Profile updates ---

    def test_github_user_can_update_profile_without_password
      user = create_test_user(email: 'gh@example.com', generated_password: true)
      sign_in user

      get edit_user_registration_path
      assert_select 'input[name=?]', 'user[current_password]', count: 0

      put user_registration_path, params: {
        user: { name: 'New Name', phone_number: '254711000000', github_username: 'new-gh', email: 'gh@example.com' }
      }

      assert_redirected_to root_path
      user.reload
      assert_equal 'New Name', user.name
      assert_equal '254711000000', user.phone_number
      assert_equal 'new-gh', user.github_username
    end

    def test_github_user_can_set_a_password_and_then_needs_it
      user = create_test_user(email: 'gh2@example.com', generated_password: true)
      sign_in user

      put user_registration_path, params: {
        user: { password: 'mynewpassword', password_confirmation: 'mynewpassword' }
      }

      user.reload
      assert user.valid_password?('mynewpassword')
      assert_not user.generated_password?
    end

    def test_password_user_can_update_profile_without_current_password
      user = create_test_user(email: 'pw@example.com')
      sign_in user

      put user_registration_path, params: { user: { name: 'Renamed' } }

      assert_redirected_to root_path
      assert_equal 'Renamed', user.reload.name
    end

    def test_password_user_needs_current_password_to_change_email
      user = create_test_user(email: 'pw2@example.com')
      sign_in user

      put user_registration_path, params: { user: { email: 'changed@example.com' } }

      assert_response :unprocessable_content
      assert_nil user.reload.unconfirmed_email
    end

    # --- Account deletion ---

    def test_user_can_delete_account
      user = users(:member) # has chapter memberships
      sign_in user

      assert_difference('User.count', -1) do
        assert_difference('UsersChapter.count', -user.users_chapters.count) do
          delete user_registration_path
        end
      end
      assert_redirected_to root_path
    end
  end
end
