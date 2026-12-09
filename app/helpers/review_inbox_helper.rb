# frozen_string_literal: true

module ReviewInboxHelper
  # Chapter admins and organization admins: anyone with proposals to review
  def reviewer?
    user_signed_in? && can?(:review_proposals, Event)
  end

  # New (submitted) proposals across the events the current user reviews.
  # One query, only for reviewers, memoized for the request.
  def new_proposals_to_review_count
    return 0 unless reviewer?

    @new_proposals_to_review_count ||=
      TalkProposal.where(status: 'submitted',
                         event_id: Event.accessible_by(current_ability, :review_proposals).select(:id)).count
  end
end
