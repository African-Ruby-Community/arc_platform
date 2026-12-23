# frozen_string_literal: true

# After signing in, nothing opens until the second step is done. Applies to
# every controller; /admin has the same check in config/routes.rb.
module TwoFactorGate
  extend ActiveSupport::Concern

  included do
    before_action :require_two_factor
  end

  private

  def require_two_factor
    return if !user_signed_in? || two_factor_session.passed?

    remember_where_they_were_going
    flash.keep
    redirect_to current_user.two_factor_enabled? ? two_factor_challenge_path : new_two_factor_path
  end

  # Not the setup page itself, which can come in between
  def remember_where_they_were_going
    return if controller_name == 'two_factors' || !request.get? || !request.format.html? || turbo_frame_request?

    session[:two_factor_return_to] = request.fullpath
  end

  def two_factor_session
    TwoFactorSession.new(warden)
  end

  def two_factor_error(credential)
    return t('two_factor.wrong_code') unless credential.blocked?

    t('two_factor.blocked', minutes: ((credential.blocked_until - Time.current) / 60).ceil)
  end

  def two_factor_return_path
    url_from(session.delete(:two_factor_return_to)) || root_path # never another site
  end
end
