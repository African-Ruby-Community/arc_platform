# frozen_string_literal: true

##
# Devise override Registration controller
module Users
  class RegistrationsController < Devise::RegistrationsController
    ##
    # Devise override Registration create action
    # allow_unathenticated_access only: [:new, :create]
    before_action :verify_turnstile, only: [:create]
    before_action :suppress_normal_signup_github_username, only: [:create]
    before_action :forget_github_data, only: [:new], if: -> { params[:github] == 'off' }

    helper_method :github_data

    def create
      super do
        join_chosen_chapter(resource) if resource.persisted?
        session.delete('devise.github_data') if resource.persisted?
      end
    end

    protected

    # GitHub sign up that couldn't finish in the OAuth callback (usually a private
    # GitHub email): prefill what GitHub gave us, the user types an email if needed,
    # and we generate the password. A typed email goes through normal confirmation.
    def build_resource(hash = {})
      super
      apply_github_data(resource) if github_data
      apply_account_invite(resource) if action_name == 'new' && params[:invite_token].present?
    end

    # Ask for the current password only when changing email or password, and never
    # for accounts whose password was generated for them (GitHub sign up).
    def update_resource(resource, params)
      return resource.update_with_password(params) if resource.requires_current_password_for?(params)

      params = params.except(:current_password)
      params = params.except(:password, :password_confirmation) if params[:password].blank?
      resource.update(params)
    end

    # Land on the sign-in page after sign up: it has the "check your email" flash
    # and the "resend confirmation instructions" link.
    def after_inactive_sign_up_path_for(_resource)
      new_user_session_path
    end

    private

    # Chapter is optional at sign up ("I'll choose later")
    def join_chosen_chapter(user)
      chapter = Chapter.find_by(id: params[:chapter_id]) if params[:chapter_id].present?
      user.join_chapter(chapter) if chapter
    end

    # GitHub details from an unfinished GitHub sign up, while not expired
    def github_data
      data = session['devise.github_data'].presence
      return unless data
      return data if data['expires_at'].to_i > Time.current.to_i

      session.delete('devise.github_data')
      nil
    end

    # From the invite emailed to guests after an event. They still confirm the
    # email; their registrations are linked to the account then.
    def apply_account_invite(user)
      registration = EventRegistration.find_by_token_for(:account_invite, params[:invite_token])
      return unless registration

      user.email = registration.email if user.email.blank?
      user.name = registration.name if user.name.blank?
    end

    def link_github_identity(user)
      user.skip_github_verification = true
      user.provider = github_data['provider']
      user.uid = github_data['uid']
    end

    # "Use email and password instead"
    def forget_github_data
      session.delete('devise.github_data')
    end

    def apply_github_data(user)
      info = github_data['info'] || {}
      nickname = info['nickname'].presence

      user.email = info['email'] if user.email.blank? && info['email'].present?
      user.name = info['name'].presence || nickname if user.name.blank?
      link_github_identity(user)
      User.assign_github_username(user, nickname) if nickname
      # No GitHub email: they choose a password too, so they can also sign in
      # with the email they type here
      user.assign_generated_password if info['email'].present?
    end

    def verify_turnstile
      token = params['cf-turnstile-response']
      return if TurnstileVerifier.new(token, request.remote_ip).verify

      handle_failed_turnstile_verification
    end

    def handle_failed_turnstile_verification
      build_resource(sign_up_params)
      clean_up_passwords(resource)
      flash.now[:alert] = I18n.t('turnstile.errors.registration_failed')
      render :new, status: :unprocessable_content
    end

    # For normal (email/password) signups, drop any provided github_username so
    # users are not blocked by uniqueness constraints or external checks. OAuth
    # flow will still populate github_username via callback/session.
    def suppress_normal_signup_github_username
      return unless params[:user].is_a?(ActionController::Parameters)

      # Phone number and GitHub username are set from the profile page, not at sign up
      params[:user].delete(:github_username)
      params[:user].delete(:phone_number)
    end
  end
end
