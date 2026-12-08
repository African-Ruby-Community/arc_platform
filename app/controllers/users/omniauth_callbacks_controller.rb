# frozen_string_literal: true

module Users
  class OmniauthCallbacksController < Devise::OmniauthCallbacksController
    # Handles successful GitHub OAuth authentication
    def github
      auth_data = request.env['omniauth.auth']

      # Handle case where auth data is completely missing
      if auth_data.blank?
        redirect_to root_path, alert: 'Authentication failed. Please try again.'
        return
      end

      @user = User.from_omniauth(auth_data)

      if @user.persisted?
        sign_in_with_github
      else
        # Keep only what the sign up form needs: the full auth hash can overflow
        # the 4KB cookie session.
        session['devise.github_data'] = slim_auth_data(auth_data)
        redirect_to new_user_registration_url, alert: signup_alert(auth_data)
      end
    end

    # Handles OAuth authentication failures
    def failure
      # Log the failure for debugging (optional)
      Rails.logger.warn "OAuth authentication failed: #{failure_message}"

      # Redirect to root with appropriate error message
      redirect_to root_path, alert: 'Authentication failed. Please try again or use email/password login.'
    end

    GITHUB_SIGNUP_TTL = 15.minutes

    private

    # First-time GitHub users go to "My chapters" to pick a chapter (skippable).
    def sign_in_with_github
      set_flash_message(:notice, :success, kind: 'GitHub') if is_navigational_format?

      if @user.previously_new_record? && @user.users_chapters.none?
        sign_in @user, event: :authentication
        # Came here to do something (e.g. submit a talk): go back there instead
        redirect_to stored_location_for(:user) || memberships_path(welcome: 1)
      else
        sign_in_and_redirect @user, event: :authentication
      end
    end

    def slim_auth_data(auth_data)
      info = auth_data['info'] || {}
      {
        'provider' => auth_data['provider'],
        'uid' => auth_data['uid'].to_s,
        # Unfinished GitHub sign ups expire (shared computers at meetups)
        'expires_at' => GITHUB_SIGNUP_TTL.from_now.to_i,
        'info' => {
          'email' => info['email'].presence,
          'name' => info['name'].presence,
          'nickname' => info['nickname'].presence
        }
      }
    end

    def signup_alert(auth_data)
      if auth_data.dig('info', 'email').blank?
        I18n.t('devise.omniauth_callbacks.github_email_missing')
      else
        I18n.t('devise.omniauth_callbacks.github_signup_incomplete')
      end
    end

    # Extract failure message from omniauth failure
    def failure_message
      request.env['omniauth.error']&.message || 'Unknown error'
    end
  end
end
