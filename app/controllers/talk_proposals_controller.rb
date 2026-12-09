# frozen_string_literal: true

# Speaker side of talk proposals: submit to an event's open CFP, then view,
# edit and withdraw your own proposals ("My talks").
#
# Guests who open the submit form are sent to sign in (or sign up) by
# authenticate_user!, and Devise brings them back here afterwards.
class TalkProposalsController < ApplicationController
  before_action :set_event, only: %i[new create]
  before_action :ensure_cfp_open, only: %i[new create]
  before_action :set_proposal, only: %i[show edit update withdraw]

  # GET /talk_proposals
  def index
    @proposals = TalkProposal.accessible_by(current_ability).where(user: current_user)
                             .includes(:event).recent_first
  end

  # GET /talk_proposals/1
  def show
    authorize! :read, @proposal
  end

  # GET /events/:event_id/talk_proposals/new
  def new
    @proposal = @event.talk_proposals.new(user: current_user, speaker_bio: TalkProposal.last_bio_for(current_user),
                                          **TalkProposal.contact_defaults_for(current_user))
    authorize! :create, @proposal
  end

  # GET /talk_proposals/1/edit
  def edit
    authorize! :update, @proposal
  end

  # POST /events/:event_id/talk_proposals
  def create
    @proposal = @event.talk_proposals.new(proposal_params.merge(user: current_user))
    authorize! :create, @proposal

    if @proposal.save
      TalkProposalMailer.deliver_safely(TalkProposalMailer.with(proposal: @proposal).submitted)
      redirect_to @proposal, notice: t('talk_proposals.flash.submitted')
    else
      render :new, status: :unprocessable_content
    end
  end

  # PATCH /talk_proposals/1
  def update
    authorize! :update, @proposal

    if @proposal.update(proposal_params)
      redirect_to @proposal, notice: t('talk_proposals.flash.updated')
    else
      render :edit, status: :unprocessable_content
    end
  end

  # PATCH /talk_proposals/1/withdraw
  def withdraw
    authorize! :withdraw, @proposal
    @proposal.withdraw!
    redirect_to talk_proposals_path, notice: t('talk_proposals.flash.withdrawn')
  end

  private

  def set_event
    @event = Event.published.find_by!(slug: params[:event_id])
  end

  def ensure_cfp_open
    return if @event.cfp_open?

    redirect_to event_path(@event), alert: t('talk_proposals.flash.cfp_closed')
  end

  def set_proposal
    @proposal = TalkProposal.find(params[:id])
  end

  def proposal_params
    params.expect(talk_proposal: %i[title abstract details format level speaker_bio delivery
                                    contact_email whatsapp_number])
  end
end
