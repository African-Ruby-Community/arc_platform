# frozen_string_literal: true

# A chapter's team, picked from its members:
# - organizers run the chapter on the ground and are listed on its page
# - admins maintain it on the platform (events, talk reviews)
# The two are independent. Chapter admins mark organizers; only organization
# admins make chapter admins. Only the membership changes: no user or
# membership is ever created or removed here.
class ChapterTeamController < ApplicationController
  MEMBERS_PER_PAGE = 25

  before_action :set_chapter
  before_action { authorize! :manage_team, @chapter }
  before_action :set_membership, only: :update

  # GET /chapters/:chapter_id/team
  def index
    @query = params[:q].to_s.strip
    @pagy, @memberships = pagy(searched_memberships, limit: MEMBERS_PER_PAGE)
  end

  # PATCH /chapters/:chapter_id/team/:id  with organizer=true|false or admin=true|false
  def update
    change = %i[admin organizer].find { |key| params.key?(key) }
    return head :bad_request unless change

    value = ActiveModel::Type::Boolean.new.cast(params[change])
    change == :admin ? update_admin(value) : @membership.update!(organizer: value)

    redirect_to chapter_team_members_path(@chapter, q: params[:q].presence, page: params[:page].presence),
                notice: t("chapter_team.flash.#{change}_#{value ? 'added' : 'removed'}",
                          name: @membership.user.name, chapter: @chapter.name)
  end

  private

  # Platform rights: organization admins only
  def update_admin(value)
    authorize! :manage_admins, @chapter
    @membership.update!(role: value ? :admin : :member)
  end

  def set_chapter
    @chapter = Chapter.find(params[:chapter_id])
  end

  # Only people who already belong to this chapter
  def set_membership
    @membership = @chapter.users_chapters.includes(:user).find(params[:id])
  end

  # Team first, then everyone else by name. Searching by email (and seeing it)
  # is for organization admins only.
  def searched_memberships
    memberships = @chapter.users_chapters.joins(:user).includes(:user)
                          .order(organizer: :desc, role: :desc).order('users.name')
    return memberships if @query.blank?

    pattern = "%#{User.sanitize_sql_like(@query)}%"
    if can?(:manage_admins, @chapter)
      memberships.where('users.name ILIKE :pattern OR users.email ILIKE :pattern', pattern: pattern)
    else
      memberships.where('users.name ILIKE :pattern', pattern: pattern)
    end
  end
end
