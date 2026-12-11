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

  # GitHub photo, or the member's initial when they have no GitHub username.
  # size is the Tailwind size class (e.g. 'w-12 h-12'); text sizes the initial.
  def member_avatar(user, size: 'w-12 h-12', text: 'text-lg', **options)
    classes = "#{size} rounded-full flex-shrink-0 #{options.delete(:class)}"
    if (url = user.avatar_url)
      image_tag url, alt: '', loading: 'lazy', class: "#{classes} object-cover bg-gray-100", **options
    else
      tag.div(class: "#{classes} bg-ruby-600 flex items-center justify-center", **options) do
        tag.span(user.name.to_s.first.to_s.upcase, class: "text-white font-bold #{text}")
      end
    end
  end

  # GitHub logo and @username, linking to the member's GitHub profile
  def github_link(user, **options)
    return unless user.github_url

    classes = "inline-flex items-center gap-1 font-medium #{options.delete(:class) || 'text-ruby-600 hover:text-ruby-700'}"
    link_to user.github_url, target: '_blank', rel: 'noopener', class: classes, **options do
      safe_join([tag.i(class: 'fa-brands fa-github', aria: { hidden: true }), "@#{user.github_handle}"], ' ')
    end
  end
end
