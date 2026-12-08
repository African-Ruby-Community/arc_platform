# frozen_string_literal: true

class ConferencesController < ApplicationController
  skip_before_action :authenticate_user!, only: %i[index]

  # GET /conferences
  def index
    # Filter only conference-type events that are published
    @conferences = Event.published.conferences.includes(:chapter, :speakers, :ticket_tiers)

    # ARC's own African (international) conferences are listed separately from chapter conferences
    @international_conferences = @conferences.international.upcoming.order(:start_datetime)

    # Separate upcoming and past conferences
    @upcoming_conferences = @conferences.upcoming.order(:start_datetime)
    @past_conferences = @conferences.past.order(start_datetime: :desc)

    # Featured conference is the first upcoming conference
    # Featured conference: the next international one, else the next chapter one
    @featured_conference = @international_conferences.first || @upcoming_conferences.first
  end
end
