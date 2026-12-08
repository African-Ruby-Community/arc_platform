# frozen_string_literal: true

# "My chapters": lets a signed-in user join and leave chapters and pick their
# main chapter, without the Devise profile form (no password needed).
#
# Routes use the chapter id as :id, so chapter pages can link here directly.
# Joining only ever creates a regular member: admin rights are given by
# organization admins.
class MembershipsController < ApplicationController
  before_action :set_membership, only: %i[update destroy]

  # GET /profile/chapters
  def index
    @memberships = current_user.users_chapters.includes(chapter: :country).order(main_chapter: :desc, created_at: :asc)
    @joinable_chapters = Chapter.where.not(id: @memberships.map(&:chapter_id))
    @welcome = params[:welcome].present?
  end

  # POST /profile/chapters
  def create
    chapter = Chapter.find_by(id: params[:chapter_id])
    return redirect_back_or_to(memberships_path, alert: t('memberships.choose_chapter')) unless chapter

    membership = current_user.join_chapter(chapter)
    if membership.persisted?
      redirect_back_or_to memberships_path, notice: t('memberships.joined', chapter: chapter.name)
    else
      redirect_back_or_to memberships_path, alert: membership.errors.full_messages.to_sentence
    end
  end

  # PATCH /profile/chapters/:id  (sets the main chapter)
  def update
    @membership.make_main!
    redirect_to memberships_path, notice: t('memberships.main_set', chapter: @membership.chapter.name)
  end

  # DELETE /profile/chapters/:id
  def destroy
    chapter = @membership.chapter

    UsersChapter.transaction do
      @membership.destroy!
      promote_new_main if @membership.main_chapter?
    end

    redirect_back_or_to memberships_path, notice: t('memberships.left', chapter: chapter.name)
  end

  private

  def set_membership
    @membership = current_user.users_chapters.find_by!(chapter_id: params[:id])
  end

  # Keep one main chapter while the user still belongs to any
  def promote_new_main
    current_user.users_chapters.order(:created_at).first&.make_main!
  end
end
