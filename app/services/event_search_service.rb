# frozen_string_literal: true

# Searches published events.
#
# With no date filter it returns upcoming events, soonest first. `date: 'past'`
# returns past events, most recent first; `date: 'all'` returns every published
# event. Other date filters (today, this_week, this_month) use the app time zone.
class EventSearchService
  DATE_FILTERS = %w[upcoming today this_week this_month past all].freeze
  DEFAULT_DATE_FILTER = 'upcoming'

  def initialize(params = {})
    @query = params[:query]
    @location = params[:location]
    @date_filter = DATE_FILTERS.include?(params[:date]) ? params[:date] : DEFAULT_DATE_FILTER
    @country = params[:country]
    @event_type = params[:event_type]
  end

  def call
    events = Event.published.includes(:chapter, :speakers)
    events = filter_by_query(events) if @query.present?
    events = filter_by_location(events) if @location.present?
    events = filter_by_date(events)
    events = filter_by_type(events) if @event_type.present?
    events = filter_by_country(events) if @country.present?
    events.order(start_datetime: @date_filter == 'past' ? :desc : :asc)
  end

  private

  # "%" and "_" in the search are matched literally
  def like(value)
    "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s)}%"
  end

  def filter_by_query(events)
    events.where('events.title ILIKE :q OR events.description ILIKE :q', q: like(@query))
  end

  def filter_by_location(events)
    # Search across event location name, chapter location (city), and chapter country name
    events
      .left_joins(chapter: :country)
      .where(
        'events.location_name ILIKE :q OR chapters.location ILIKE :q OR countries.name ILIKE :q',
        q: like(@location)
      )
  end

  # Time.current ranges (not Date ranges) so the whole last day is included and
  # boundaries follow the app time zone.
  def filter_by_date(events)
    case @date_filter
    when 'today' then events.where(start_datetime: Time.current.all_day)
    when 'this_week' then events.where(start_datetime: Time.current.all_week)
    when 'this_month' then events.where(start_datetime: Time.current.all_month)
    when 'past' then events.past
    when 'all' then events
    else events.upcoming
    end
  end

  # The country dropdown sends an id: match it exactly. Name matching belongs to
  # the free-text location filter.
  def filter_by_country(events)
    events.joins(:chapter).where(chapters: { country_id: @country })
  end

  def filter_by_type(events)
    events.where(event_type: @event_type)
  end
end
