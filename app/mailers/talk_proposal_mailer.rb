# frozen_string_literal: true

class TalkProposalMailer < ApplicationMailer
  helper :talk_proposals

  # Confirmation to the speaker after submitting a proposal
  def submitted
    @proposal = params[:proposal]
    @event = @proposal.event
    @user = @proposal.user

    mail(to: @user.email, subject: t('talk_proposal_mailer.submitted.subject', event: @event.title))
  end
end
