# frozen_string_literal: true

# An organization admin removes two-step sign-in for someone who lost their
# phone and backup codes: /members/:member_slug/two_factor_reset
class TwoFactorResetsController < ApplicationController
  def create
    member = User.find_by!(profile_slug: params[:member_slug])
    authorize! :reset_two_factor, member

    if member != current_user && member.two_factor_enabled?
      member.two_factor_credential.destroy!
      Rails.logger.info("Two-step sign-in of user #{member.id} reset by user #{current_user.id}")
      SecurityMailer.deliver_safely(SecurityMailer.with(user: member, change: :reset).two_factor_changed)
      flash[:notice] = t('two_factor.reset.done', name: member.name)
    end
    redirect_to helpers.member_profile_path(member)
  end
end
