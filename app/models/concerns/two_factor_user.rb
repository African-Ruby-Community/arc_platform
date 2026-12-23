# frozen_string_literal: true

# Two-step sign-in: anyone can turn it on, organization admins must
module TwoFactorUser
  extend ActiveSupport::Concern

  included do
    has_one :two_factor_credential, dependent: :destroy, inverse_of: :user
  end

  def two_factor_enabled?
    two_factor_credential&.enabled? || false
  end

  # Add chapter admins here once they've had time to set it up
  def two_factor_mandatory?
    organization_admin?
  end
end
