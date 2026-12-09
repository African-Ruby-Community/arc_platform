# frozen_string_literal: true

# Member profiles (/members/:slug). Signed-in users only (ApplicationController
# requires sign in). A private profile is visible to its owner and organization
# admins; everyone else gets a 404 so its existence isn't revealed.
class MembersController < ApplicationController
  def show
    @member = User.find_by!(profile_slug: params[:slug])
    raise ActiveRecord::RecordNotFound unless can?(:read, @member)

    @memberships = @member.users_chapters.includes(chapter: :country).order(main_chapter: :desc)
    @accepted_talks = @member.accepted_talks
    @projects = @member.contributed_projects.order(:name)
  end
end
