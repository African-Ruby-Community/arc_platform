# frozen_string_literal: true

class ChaptersController < ApplicationController
  ALL_COUNTRIES = 'all'

  include ActiveStorage::SetCurrent

  before_action :set_chapter, only: %i[show]
  skip_before_action :authenticate_user!, only: %i[index show]

  # GET /chapters or /chapters.json
  def index
    @countries = Country.joins(:chapters).distinct.order(:name)
    @country_param = determine_country_param
    @chapters = filter_chapters_by_country.includes(:country, image_attachment: :blob).order(:name).to_a
    load_card_details
    load_country_data if @country_param
  end

  # GET /chapters/1 or /chapters/1.json
  def show
    @upcoming_events = @chapter.upcoming_events
    @past_events = @chapter.past_events
    @featured_projects = @chapter.projects.featured.to_a
    @member_count = @chapter.member_count
    @organizers = @chapter.organizers.order(:name)
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_chapter
    @chapter = Chapter.find(params[:id])
  end

  # Kenya by default; ?country=all shows every chapter (nil = no filter)
  def determine_country_param
    return if params[:country] == ALL_COUNTRIES

    params[:country].presence || Country.find_by(name: 'Kenya')&.id&.to_s
  end

  def filter_chapters_by_country
    chapters = Chapter.all
    @country_param ? chapters.where(country_id: @country_param) : chapters
  end

  # Member counts, next event and the viewer's memberships for every card,
  # in a fixed number of queries
  def load_card_details
    chapter_ids = @chapters.map(&:id)
    @member_counts = UsersChapter.where(chapter_id: chapter_ids).group(:chapter_id).count
    @next_events = next_events_for(chapter_ids)
    @my_chapter_ids = user_signed_in? ? current_user.users_chapters.pluck(:chapter_id).to_set : Set.new
  end

  # The soonest upcoming published event per chapter, keyed by chapter id
  def next_events_for(chapter_ids)
    Event.published.upcoming
         .where(chapter_id: chapter_ids)
         .select('DISTINCT ON (events.chapter_id) events.*')
         .order(:chapter_id, :start_datetime)
         .index_by(&:chapter_id)
  end

  def load_country_data
    @upcoming_events = load_upcoming_events
  end

  def load_upcoming_events
    Event
      .published
      .upcoming
      .joins(:chapter)
      .where(chapters: { country_id: @country_param })
      .includes(image_attachment: :blob)
      .order(:start_datetime)
  end
end
