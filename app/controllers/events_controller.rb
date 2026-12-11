# frozen_string_literal: true

class EventsController < ApplicationController
  include ActiveStorage::SetCurrent

  before_action :set_event, only: %i[show edit update destroy]
  before_action :authorize_event, only: %i[show edit update destroy]
  before_action :authorize_create, only: %i[new create]
  skip_before_action :authenticate_user!, only: %i[index show]

  # GET /events
  def index
    @events = EventSearchService.new(search_params).call
    @countries = Country.order(:name)
    @pagy, @events = pagy(@events)
    # "Your drafts": not on search requests, which only refresh the results.
    # Loaded once here, so the view checks, counts and lists it without more queries.
    @drafts = user_signed_in? && !turbo_frame_request? ? Event.drafts_editable_by(current_ability).to_a : []
  end

  # GET /events/1
  def show
    # Same chapter, or other international conferences for ARC-run events
    @related_events = Event.published
                           .where(chapter_id: @event.chapter_id, international: @event.international)
                           .where.not(id: @event.id)
                           .upcoming
                           .limit(3)
  end

  # GET /events/new
  def new
    @event = Event.new
    @chapters = manageable_chapters
  end

  # GET /events/1/edit
  def edit
    @chapters = manageable_chapters
  end

  # POST /events
  def create
    @event = assign_event_attributes(Event.new)
    # Re-check against the submitted chapter_id so it can't point at a chapter the user doesn't administer
    authorize! :create, @event

    if @event.save
      redirect_to @event, notice: 'Event was successfully created.'
    else
      @chapters = manageable_chapters
      render :new, status: :unprocessable_content
    end
  end

  # PATCH/PUT /events/1
  def update
    assign_event_attributes(@event)
    # Re-check in case chapter_id was changed to a chapter the user doesn't administer
    authorize! :update, @event

    if @event.save
      redirect_to @event, notice: 'Event was successfully updated.'
    else
      @chapters = manageable_chapters
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /events/1
  def destroy
    @event.destroy
    redirect_to events_url, notice: 'Event was successfully destroyed.'
  end

  private

  def set_event
    @event = Event.find_by!(slug: params[:id])
  end

  def authorize_event
    case action_name.to_sym
    when :show
      authorize! :read, @event
    when :edit
      authorize! :update, @event
    when :update
      authorize! :update, @event
    when :destroy
      authorize! :destroy, @event
    end
  end

  # Times typed in the form ("2027-05-21T18:00") are wall-clock times in the
  # event's time zone: parse them in that zone explicitly
  def assign_event_attributes(event)
    attributes = event_params
    zone = Event.time_zone_for(attributes[:timezone].presence || event.timezone)
    Event::TIME_ATTRIBUTES.each do |attribute|
      attributes[attribute] = parse_in_zone(zone, attributes[attribute]) if attributes.key?(attribute)
    end
    event.assign_attributes(attributes)
    event
  end

  def parse_in_zone(zone, value)
    value.presence && zone.parse(value)
  rescue ArgumentError
    nil # invalid date: the model's presence validation reports it
  end

  def manageable_chapters
    (current_user.organization_admin? ? Chapter.all : current_user.administered_chapters).order(:name)
  end

  def authorize_create
    authorize! :create, Event
  end

  def event_params
    permitted = params.expect(
      event: [:title, :description, :start_datetime, :end_datetime,
              :status, :event_type, :location_name,
              :payment_status, :price_cents, :chapter_id, :image,
              :cfp_opens_at, :cfp_closes_at, :cfp_description, :international, :ticket_url, :timezone,
              # [[...]]: nested rows arrive as a numbered hash; a plain %i[] silently drops them
              { speakers_attributes: [%i[id name bio photo _destroy]],
                ticket_tiers_attributes: [%i[id name price currency description position _destroy]] }]
    )
    # Only organization admins run international conferences
    permitted.delete(:international) unless current_user.organization_admin?
    permitted
  end

  def search_params
    params.permit(:query, :location, :date, :country, :event_type)
  end
end
