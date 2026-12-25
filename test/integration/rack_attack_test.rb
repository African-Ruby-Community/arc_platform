# frozen_string_literal: true

require 'test_helper'

class RackAttackTest < ActionDispatch::IntegrationTest
  setup do
    @previous_store = Rack::Attack.cache.store
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
    Rack::Attack.enabled = true
    Rack::Attack.reset!
    GithubAccountVerifier.stubs(:exists?).returns(true)
  end

  teardown do
    Rack::Attack.enabled = false
    Rack::Attack.cache.store = @previous_store
  end

  def sign_up(index)
    with_turnstile(success: true) do
      post user_registration_path, params: {
        user: { email: "venue#{index}@example.com", name: "Attendee #{index}",
                password: 'password-1234', password_confirmation: 'password-1234' },
        'cf-turnstile-response': 'token'
      }
    end
  end

  test 'ten signups from one IP within an hour are not throttled' do
    10.times do |i|
      sign_up(i)
      assert_not_equal 429, response.status, "signup #{i + 1} was throttled"
    end
    assert_equal 10, User.where('email LIKE ?', 'venue%').count
  end

  def sign_in_from(ip, email: 'someone@example.com', password: 'wrong', path: '/users/sign_in')
    post path, params: { user: { email: email, password: password } }, headers: { 'REMOTE_ADDR' => ip }
    response.status
  end

  test 'guessing passwords for one account is limited, even from many addresses' do
    freeze_time do
      statuses = Array.new(6) { |i| sign_in_from("198.51.100.#{i + 1}", password: "guess-#{i}") }

      assert_not_includes statuses.first(5), 429
      assert_equal 429, statuses.last
      assert_not_equal 429, sign_in_from('198.51.100.7', email: 'other@example.com')
    end
  end

  test 'the sign-in limit also covers /users/sign_in.html' do
    freeze_time do
      statuses = Array.new(6) do |i|
        sign_in_from('198.51.100.1', email: "person#{i}@example.com", path: '/users/sign_in.html')
      end

      assert_equal 429, statuses.last
    end
  end

  test 'signing in with JSON is refused before the password is checked' do
    user = create_test_user(email: 'member@example.com')

    ['wrong', user.password].each do |password|
      with_turnstile(success: true) do
        post '/users/sign_in', params: { user: { email: user.email, password: password }, 'cf-turnstile-response': 'token' },
                               as: :json
      end

      assert_response :unsupported_media_type
      assert_empty response.body
    end
    assert_nil controller.current_user
  end

  test 'neither the password nor the email is kept in the counters' do
    keys = []
    store = Rack::Attack.cache.store
    store.stubs(:increment).with { |key, *| keys << key }.returns(1)
    sign_in_from('198.51.100.1', email: 'someone@example.com', password: 'my-secret')

    assert(keys.any? { |key| key.include?('logins/email') })
    assert_no_match(/my-secret|someone/, keys.join)
  end

  test 'sign-in fields of the wrong shape do not break the limits' do
    post '/users/sign_in', params: { user: 'text' }

    assert_not_equal 500, response.status
  end

  test 'throttled requests get a friendly translated page' do
    20.times { |i| sign_up(i) }
    sign_up(21)

    assert_response :too_many_requests
    assert_match I18n.t('rate_limit.title'), response.body
    assert response.headers['Retry-After'].present?

    post user_registration_path, params: { locale: 'fr' }
    assert_response :too_many_requests
    assert_match I18n.t('rate_limit.title', locale: :fr), response.body
  end

  test 'talk proposal submissions are throttled per user' do
    event = open_cfp_event
    speaker = create_test_user(email: 'prolific@example.com')
    sign_in speaker

    10.times do |i|
      post event_talk_proposals_path(event), params: { talk_proposal: proposal_attributes(title: "Talk #{i}") }
      assert_not_equal 429, response.status
    end

    post event_talk_proposals_path(event), params: { talk_proposal: proposal_attributes(title: 'One too many') }
    assert_response :too_many_requests
  end
end
