# frozen_string_literal: true

module MembersHelper
  def member_profile_path(user)
    member_path(user.profile_slug)
  end

  # A member's name, linked to their profile only when the viewer may see it
  # (signed in, and the profile is public or their own). Plain text otherwise.
  def member_name(user, name = user&.name, **link_options)
    return name unless user && user_signed_in? && can?(:read, user)

    link_to name, member_profile_path(user), **link_options
  end
end
