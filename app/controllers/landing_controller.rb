# frozen_string_literal: true

class LandingController < ApplicationController
  # People should not require authentication for following actions
  skip_before_action :authenticate_user!, only: %i[index about learn code_of_conduct privacy]
  # Homepage promotes what's coming up: the next African conference, upcoming
  # events and open calls for speakers
  def index
    upcoming = Event.published.upcoming.includes(:chapter).order(:start_datetime)
    @spotlight_conference = upcoming.conferences.international.first
    @upcoming_events = upcoming.where.not(id: @spotlight_conference&.id).limit(3)
    @open_cfps = Event.cfp_open.includes(:chapter).order(:cfp_closes_at).limit(3)
  end

  ##
  # About us page
  def about; end

  ##
  # Featured learning materials
  def learn; end

  ##
  # Code of Conduct page
  def code_of_conduct; end

  def privacy; end
end
