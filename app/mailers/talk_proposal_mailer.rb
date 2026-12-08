# frozen_string_literal: true

class TalkProposalMailer < ApplicationMailer
  helper :talk_proposals, :sharing, :event_times

  # Confirmation to the speaker after submitting a proposal
  def submitted
    @proposal = params[:proposal]
    @event = @proposal.event
    @user = @proposal.user

    mail(to: @user.email, subject: t('talk_proposal_mailer.submitted.subject', event: @event.title))
  end

  # Sent on every reviewer decision: under review, accepted or rejected
  def status_changed
    @proposal = params[:proposal]
    @event = @proposal.event
    @user = @proposal.user
    @status = t("talk_proposals.statuses.#{@proposal.status}")

    mail(to: @user.email,
         subject: t('talk_proposal_mailer.status_changed.subject', title: @proposal.title, status: @status))
  end
end
