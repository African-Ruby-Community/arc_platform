# frozen_string_literal: true

module TalkProposalsHelper
  STATUS_BADGES = {
    'submitted' => 'badge-info',
    'under_review' => 'badge-warning',
    'accepted' => 'badge-success',
    'rejected' => 'badge-error',
    'withdrawn' => 'badge-ghost'
  }.freeze

  # Language-neutral date (fr and sw have no month names configured)
  def cfp_time(time)
    time&.strftime('%Y-%m-%d %H:%M %Z')
  end

  def proposal_status_badge(proposal)
    tag.span(t("talk_proposals.statuses.#{proposal.status}"),
             class: "badge #{STATUS_BADGES.fetch(proposal.status, 'badge-ghost')}")
  end

  def proposal_option_list(kind, values)
    values.map { |value| [t("talk_proposals.#{kind}.#{value}"), value] }
  end
end
