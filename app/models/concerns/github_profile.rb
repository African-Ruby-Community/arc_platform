# frozen_string_literal: true

# A member's GitHub username: cleaned when saved, checked (format first, then
# that the account exists), and turned into profile links and avatars.
module GithubProfile
  extend ActiveSupport::Concern

  # GitHub usernames: letters, digits and single hyphens, at most 39 characters
  GITHUB_HANDLE = /\A[a-z\d](?:[a-z\d]|-(?=[a-z\d])){0,38}\z/i

  included do
    # Set when the username comes from GitHub itself (sign in with GitHub)
    attr_accessor :skip_github_verification

    normalizes :github_username, with: ->(value) { clean_github_username(value) }

    # A GitHub username must look like one (checked here, without calling GitHub)
    validate :github_username_format, if: -> { github_username.present? && github_username_changed? }

    # Validate that the GitHub account exists
    validate :github_account_exists,
             if: -> { github_username.present? && github_username_changed? && !skip_github_verification }
  end

  class_methods do
    # "@name", "github.com/name" or a pasted profile URL -> "name"
    def clean_github_username(value)
      handle = value.to_s.strip.sub(%r{\A(?:https?://)?(?:www\.)?github\.com/}i, '').sub(/\A@/, '')
      handle.split(%r{[/?#]}).first.to_s.presence
    end
  end

  # The GitHub username to link and show, or nil if there isn't a usable one.
  # Cleans values saved before usernames were normalized.
  def github_handle
    handle = self.class.clean_github_username(github_username)
    handle if handle&.match?(GITHUB_HANDLE)
  end

  def github_url
    "https://github.com/#{github_handle}" if github_handle
  end

  # GitHub avatar for profiles (nil without a usable GitHub username)
  def avatar_url(size: 200)
    "https://github.com/#{github_handle}.png?size=#{size}" if github_handle
  end

  private

  def github_username_format
    return if github_username.match?(GITHUB_HANDLE)

    errors.add(:github_username, 'must be a valid GitHub username: letters, numbers and single hyphens, up to 39 characters')
  end

  # Uses the GithubAccountVerifier service, unless the format is already wrong
  def github_account_exists
    return if errors.include?(:github_username) || GithubAccountVerifier.exists?(github_username)

    errors.add(:github_username, 'must be a valid GitHub account')
  end
end
