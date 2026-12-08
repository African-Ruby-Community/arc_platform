# frozen_string_literal: true

# Sign in and sign up with GitHub (Devise omniauth).
module GithubSignIn
  extend ActiveSupport::Concern

  module ClassMethods
    # GitHub sign in. Finds the user by their GitHub account first (works even
    # when GitHub doesn't share an email), then by email. Returns an unsaved user
    # when there is no account yet and GitHub gave no email: they finish signing
    # up with an email of their own.
    def from_omniauth(auth)
      email = auth.info.email.presence
      user = user_for_github_identity(auth) || user_for_github_email(auth, email)
      return new(name: auth.info.name.presence || auth.info.nickname) unless user

      user.skip_github_verification = true
      link_github_identity(user, auth)
      update_user_from_auth(user, auth)
      ensure_user_credentials(user)
      confirm_github_email(user, email)

      user.save
      user
    end

    def user_for_github_identity(auth)
      find_by(provider: auth.provider, uid: auth.uid.to_s) if auth.uid.present?
    end

    def user_for_github_email(auth, email)
      return unless email

      user = find_or_initialize_by(email: email)
      user.claim_for_github(auth) if user.persisted? && !user.confirmed?
      user
    end

    # Only GitHub-verified emails skip confirmation; an email the user typed
    # themselves still needs its confirmation link
    def confirm_github_email(user, email)
      user.confirmed_at ||= Time.current if email && user.email.casecmp?(email)
    end

    def link_github_identity(user, auth)
      return if auth.uid.blank? || user.uid.present?

      user.provider = auth.provider
      user.uid = auth.uid.to_s
    end

    def update_user_from_auth(user, auth)
      nickname = auth.info.nickname.presence
      display_name = auth.info.name.presence || nickname || auth.info.email.to_s.split('@').first

      user.name = display_name if user.name.blank? || user.name != display_name
      assign_github_username(user, nickname) if nickname.present?
    end

    def assign_github_username(user, nickname)
      return unless user.github_username.blank? || user.github_username == nickname
      return if User.where.not(id: user.id).exists?(github_username: nickname)

      user.github_username = nickname
    end

    def ensure_user_credentials(user)
      user.assign_generated_password if user.encrypted_password.blank?
    end
  end

  # GitHub verified that this user owns the email of an account nobody has
  # confirmed yet. Whoever created that account may have squatted the address,
  # so the GitHub user takes it over: the old password, linked GitHub account,
  # pending email change and remember-me cookie no longer work.
  def claim_for_github(auth)
    assign_generated_password
    self.provider = auth.provider
    self.uid = auth.uid.to_s
    self.unconfirmed_email = nil
    self.remember_created_at = nil
  end
end
