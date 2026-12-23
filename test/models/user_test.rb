# frozen_string_literal: true

# == Schema Information
#
# Table name: users
#
#  id                     :bigint           not null, primary key
#  confirmation_sent_at   :datetime
#  confirmation_token     :string
#  confirmed_at           :datetime
#  current_sign_in_at     :datetime
#  current_sign_in_ip     :string
#  email                  :string           default(""), not null
#  encrypted_password     :string           default(""), not null
#  failed_attempts        :integer          default(0), not null
#  github_username        :string
#  last_sign_in_at        :datetime
#  last_sign_in_ip        :string
#  locked_at              :datetime
#  name                   :string
#  phone_number           :string
#  remember_created_at    :datetime
#  reset_password_sent_at :datetime
#  reset_password_token   :string
#  role                   :integer
#  sign_in_count          :integer          default(0), not null
#  unconfirmed_email      :string
#  unlock_token           :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#
# Indexes
#
#  index_users_on_confirmation_token    (confirmation_token) UNIQUE
#  index_users_on_email                 (email) UNIQUE
#  index_users_on_github_username       (github_username) UNIQUE
#  index_users_on_reset_password_token  (reset_password_token) UNIQUE
#  index_users_on_unlock_token          (unlock_token) UNIQUE
#
require 'test_helper'
require 'ostruct'

class UserTest < ActiveSupport::TestCase
  setup do
    @valid_attributes = {
      email: 'test@example.com',
      name: 'Test User',
      password: 'password-1234',
      password_confirmation: 'password-1234'
    }
  end

  test 'should be valid with valid attributes' do
    # Mock the GitHub account verification to return true
    GithubAccountVerifier.stubs(:exists?).returns(true)

    user = User.new(@valid_attributes)
    assert user.valid?, 'User should be valid with valid attributes'
  end

  test 'should be valid without a github_username' do
    user = User.new(@valid_attributes.merge(github_username: nil))
    assert user.valid?, 'User should be valid without github_username'
  end

  test 'should be valid with a github_username when account exists' do
    # Mock the GitHub account verification to return true
    GithubAccountVerifier.stubs(:exists?).returns(true)

    user = User.new(@valid_attributes)
    assert user.valid?, 'User should be valid with valid github_username'
  end

  test 'a github_username that cannot be a GitHub username is rejected without asking GitHub' do
    GithubAccountVerifier.expects(:exists?).never

    user = User.new(@valid_attributes.merge(github_username: 'not a handle!'))
    assert_not user.valid?
    assert_match(/valid GitHub username/, user.errors[:github_username].join)
  end

  test 'should not be valid with a non-existent github account' do
    # Mock the GitHub account verification to return false
    GithubAccountVerifier.stubs(:exists?).returns(false)

    user = User.new(@valid_attributes.merge(github_username: 'nonexistent-user'))
    assert_not user.valid?
    assert_includes user.errors[:github_username], 'must be a valid GitHub account'
  end

  test 'should create user from omniauth data' do
    auth_data = OpenStruct.new(
      info: OpenStruct.new(
        email: 'oauth@example.com',
        name: 'OAuth User',
        nickname: 'oauth-user'
      )
    )

    user = User.from_omniauth(auth_data)

    assert user.persisted?, 'User should be saved'
    assert_equal 'oauth@example.com', user.email
    assert_equal 'OAuth User', user.name
    assert_equal 'oauth-user', user.github_username
    assert user.confirmed_at.present?, 'OAuth user should be auto-confirmed'
  end

  test 'should find existing user from omniauth data' do
    existing_user = User.create!(@valid_attributes.merge(email: 'existing@example.com', confirmed_at: Time.current))

    auth_data = OpenStruct.new(
      info: OpenStruct.new(
        email: 'existing@example.com',
        name: 'Updated Name',
        nickname: 'updated-username'
      )
    )

    user = User.from_omniauth(auth_data)

    assert_equal existing_user.id, user.id, 'Should return existing user'
    assert_equal existing_user.email, user.email
  end

  test 'from_omniauth returns an unsaved user when GitHub shares no email' do
    auth_data = OpenStruct.new(info: OpenStruct.new(email: nil, name: 'Private', nickname: 'private'))

    assert_no_difference 'User.count' do
      user = User.from_omniauth(auth_data)
      assert_not user.persisted?
      assert_equal 'Private', user.name
    end
  end

  test 'from_omniauth marks the generated password' do
    auth_data = OpenStruct.new(info: OpenStruct.new(email: 'gen@example.com', name: 'Gen', nickname: 'gen'))

    assert User.from_omniauth(auth_data).generated_password?
  end

  test 'deleting a user removes their chapter memberships' do
    user = users(:member)

    assert_difference 'UsersChapter.count', -user.users_chapters.count do
      user.destroy!
    end
  end

  test 'mail delivery failure does not break sign up' do
    ActionMailer::MessageDelivery.any_instance.stubs(:deliver_now).raises(StandardError, 'Brevo down')

    user = User.create!(email: 'nomail@example.com', name: 'No Mail', password: 'password-1234')
    assert user.persisted?
  end

  # --- GitHub sign in vs. accounts squatting someone's email ---

  def github_auth(uid:, email:, nickname: "gh-#{uid}")
    OmniAuth::AuthHash.new(provider: 'github', uid: uid,
                           info: { email: email, name: 'Someone', nickname: nickname })
  end

  test "GitHub sign in takes over an unconfirmed account squatting the user's email" do
    GithubAccountVerifier.stubs(:exists?).returns(true)
    squatter = User.create!(email: 'victim@example.com', password: 'attacker-pass',
                            password_confirmation: 'attacker-pass', name: 'Victim',
                            provider: 'github', uid: '666', remember_created_at: Time.current)

    owner = User.from_omniauth(github_auth(uid: '999', email: 'victim@example.com'))

    assert_equal squatter.id, owner.id
    assert owner.confirmed?
    assert_equal %w[github 999], [owner.provider, owner.uid]
    assert_not owner.valid_password?('attacker-pass'), "the squatter's password no longer works"
    assert owner.generated_password?
    assert_nil owner.remember_created_at

    attacker = User.from_omniauth(github_auth(uid: '666', email: nil))
    assert attacker.new_record?, "the squatter's GitHub account is no longer linked"
  end

  test 'GitHub sign in keeps the password and GitHub link of a confirmed account' do
    GithubAccountVerifier.stubs(:exists?).returns(true)
    user = User.create!(email: 'real@example.com', password: 'my-own-password', password_confirmation: 'my-own-password',
                        name: 'Real', provider: 'github', uid: '123')
    user.confirm

    signed_in = User.from_omniauth(github_auth(uid: '123', email: 'real@example.com'))

    assert_equal user.id, signed_in.id
    assert signed_in.valid_password?('my-own-password')
    assert_equal '123', signed_in.uid
  end

  test 'profile slug comes from the name, is unique and stays the same after a rename' do
    first = User.create!(name: 'Wanjiru Kamau', email: 'wk1@example.com', password: 'password-1234')
    second = User.create!(name: 'Wanjiru Kamau', email: 'wk2@example.com', password: 'password-1234')

    assert_equal 'wanjiru-kamau', first.profile_slug
    assert_equal 'wanjiru-kamau-1', second.profile_slug

    first.update!(name: 'Wanjiru K.')
    assert_equal 'wanjiru-kamau', first.reload.profile_slug
  end

  test 'profiles start private' do
    user = User.create!(name: 'New Member', email: 'new-member@example.com', password: 'password-1234')

    assert_not user.profile_public?
  end

  test 'bio is limited in length' do
    user = users(:member)
    user.bio = 'a' * (User::BIO_MAX_LENGTH + 1)

    assert_not user.valid?
    assert user.errors.of_kind?(:bio, :too_long)
  end

  test 'GitHub usernames are saved without @ or the profile URL' do
    GithubAccountVerifier.stubs(:exists?).returns(true)
    ['octocat', '@octocat', ' octocat ', 'github.com/octocat', 'https://github.com/octocat',
     'https://www.github.com/octocat/', 'http://github.com/octocat?tab=repositories'].each do |typed|
      user = User.new(github_username: typed)
      assert_equal 'octocat', user.github_username, typed.inspect
    end
    assert_nil User.new(github_username: ' ').github_username
  end

  test 'GitHub link and photo use a clean username, even one saved before cleaning' do
    user = users(:member)
    user.update_columns(github_username: 'https://github.com/octo-cat/') # rubocop:disable Rails/SkipsModelValidations
    assert_equal 'octo-cat', user.github_handle
    assert_equal 'https://github.com/octo-cat', user.github_url
    assert_equal 'https://github.com/octo-cat.png?size=200', user.avatar_url
    assert_equal 'https://github.com/octo-cat.png?size=64', user.avatar_url(size: 64)

    user.update_columns(github_username: 'not a username!') # rubocop:disable Rails/SkipsModelValidations
    assert_nil user.github_handle
    assert_nil user.github_url
    assert_nil user.avatar_url

    user.update_columns(github_username: nil) # rubocop:disable Rails/SkipsModelValidations
    assert_nil user.github_url
  end
end
