# frozen_string_literal: true

##
# CanCan permissions for motor_admin
module Motor
  class Ability
    include CanCan::Ability

    def initialize(user, _request)
      case user.role
      when 'organization_admin'
        can :manage, :all
        # Their own page (/two_factor) and the reset on members' profiles only
        cannot :manage, TwoFactorCredential
      end
    end
  end
end
