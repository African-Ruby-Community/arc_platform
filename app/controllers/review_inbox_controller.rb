# frozen_string_literal: true

# "Review talks": one page listing every event the reviewer can review that
# has proposals or a call for proposals, newest work first. Decisions are made
# on the per-event review pages (ProposalReviewsController).
class ReviewInboxController < ApplicationController
  CFP_FILTERS = %w[open closed all].freeze

  before_action { authorize! :review_proposals, Event }

  # GET /proposals
  def index
    @event_type = params[:event_type].presence_in(Event::EVENT_TYPES)
    @cfp = params[:cfp].presence_in(CFP_FILTERS) || 'all'
    @include_past = params[:include_past] == '1'

    events = filtered_events.to_a
    @counts = status_counts(events.map(&:id))
    @events = sort_events(events)
  end

  private

  def filtered_events
    reviewable = Event.accessible_by(current_ability, :review_proposals)
    events = reviewable.where(id: TalkProposal.select(:event_id)).or(reviewable.where.not(cfp_opens_at: nil))
    events = events.where(event_type: @event_type) if @event_type
    events = events.upcoming unless @include_past
    events = cfp_filter(events)
    events.includes(:chapter)
  end

  def cfp_filter(events)
    case @cfp
    when 'open' then events.merge(Event.cfp_open)
    when 'closed' then events.where(cfp_closes_at: ...Time.current)
    else events
    end
  end

  # { event_id => { status => count } } in one query
  def status_counts(event_ids)
    TalkProposal.where(event_id: event_ids).group(:event_id, :status).count
                .each_with_object(Hash.new { |h, k| h[k] = Hash.new(0) }) do |((event_id, status), count), counts|
      counts[event_id][status] = count
    end
  end

  # New proposals first (most new first), then open calls, then upcoming
  # before past by date
  def sort_events(events)
    now = Time.current
    events.sort_by do |event|
      new_count = @counts[event.id]['submitted']
      upcoming = event.end_datetime > now
      [-new_count, event.cfp_open?(now) ? 0 : 1, upcoming ? 0 : 1, upcoming ? event.start_datetime.to_i : -event.start_datetime.to_i]
    end
  end
end
