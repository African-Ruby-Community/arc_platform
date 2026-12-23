# frozen_string_literal: true

# Tells people about changes to how they sign in, in case it wasn't them
class SecurityMailer < ApplicationMailer
  # change: enabled, disabled or reset (by an organization admin)
  def two_factor_changed
    @user = params[:user]
    @change = params[:change]
    mail(to: @user.email, subject: t("security_mailer.two_factor_changed.subject.#{@change}"))
  end
end
