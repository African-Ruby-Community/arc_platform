# frozen_string_literal: true

# Reviewer side of talk proposals for one event: list, read and decide.
# Reviewers are the event's chapter admins and organization admins (see Ability).
class ProposalReviewsController < ApplicationController
  SORTS = { 'oldest' => { submitted_at: :asc }, 'newest' => { submitted_at: :desc } }.freeze

  before_action :set_event
  before_action :authorize_reviewer
  before_action :set_proposal, only: %i[show update]

  # GET /events/:event_id/proposals
  def index
    scope = @event.talk_proposals.accessible_by(current_ability, :review)
    @counts = scope.group(:status).count
    @status = params[:status].presence_in(TalkProposal::STATUSES)
    @format = params[:format_filter].presence_in(TalkProposal::FORMATS)
    @sort = params[:sort].presence_in(SORTS.keys) || 'oldest'

    scope = scope.where(status: @status) if @status
    scope = scope.where(format: @format) if @format
    @proposals = scope.includes(:user).order(SORTS.fetch(@sort))
  end

  # GET /events/:event_id/proposals/:id
  def show; end

  # PATCH /events/:event_id/proposals/:id
  def update
    decision = params.dig(:review, :decision).presence_in(TalkProposal::DECISIONS)
    if (error = decision_error(decision))
      return redirect_to(event_review_path(@event, @proposal), alert: error)
    end

    @proposal.decide!(decision, note: params.dig(:review, :decision_note))
    redirect_to event_review_path(@event, @proposal),
                notice: t('proposal_reviews.flash.decided', status: t("talk_proposals.statuses.#{decision}"))
  end

  private

  def set_event
    @event = Event.find_by!(slug: params[:event_id])
  end

  def authorize_reviewer
    authorize! :review, TalkProposal.new(event: @event)
  end

  def decision_error(decision)
    return t('proposal_reviews.flash.invalid') unless decision

    t('proposal_reviews.flash.withdrawn') unless @proposal.reviewable?
  end

  def set_proposal
    @proposal = @event.talk_proposals.find(params[:id])
    authorize! :review, @proposal
  end
end
