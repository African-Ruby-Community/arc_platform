# frozen_string_literal: true

class Ability
  include CanCan::Ability

  # Event types whose talk proposals chapter admins review (conferences: org admins only)
  CHAPTER_REVIEWED_EVENT_TYPES = %w[meetup workshop].freeze

  def initialize(user)
    # Define abilities for the user here. For example:
    #
    #   return unless user.present?
    #   can :read, :all
    #   return unless user.admin?
    #   can :manage, :all
    #
    # The first argument to `can` is the action you are giving the user
    # permission to do.
    # If you pass :manage it will apply to every action. Other common actions
    # here are :read, :create, :update and :destroy.
    #
    # The second argument is the resource the user can perform the action on.
    # If you pass :all it will apply to every resource. Otherwise pass a Ruby
    # class of the resource.
    #
    # The third argument is an optional hash of conditions to further filter the
    # objects.
    # For example, here the user can only update published articles.
    #
    #   can :update, Article, published: true
    #
    # See the wiki for details:
    # https://github.com/CanCanCommunity/cancancan/blob/develop/docs/define_check_abilities.md

    user ||= User.new # guest user (not logged in)

    # Everyone can read published events
    can :read, Event, status: 'published'

    return unless user.persisted?

    # Member profiles: signed-in users see public profiles, and always their own
    can :read, User, profile_public: true
    can :read, User, id: user.id

    talk_proposal_abilities(user)
    attendee_abilities(user)

    if user.organization_admin?
      can :manage, :all # Organization admin can manage everything, chapter admins (:manage_admins) included
      return
    end

    # Chapter admins manage events of the chapters they administer.
    # Hash conditions (not a block) so the rule also works with accessible_by.
    administered_chapter_ids = user.administered_chapter_ids
    return if administered_chapter_ids.empty?

    # International conferences are run by organization admins only
    can %i[create read update destroy read_materials], Event, chapter_id: administered_chapter_ids, international: false
    # Their chapter's team page: they mark organizers. Only organization admins
    # make chapter admins (:manage_admins).
    can :manage_team, Chapter, id: administered_chapter_ids
  end

  private

  # Event materials: attendees whose registration is linked to their account.
  # They keep them once the event is archived.
  def attendee_abilities(user)
    can :read_materials, Event do |event|
      event.status != 'draft' && event.registrations.active.exists?(user_id: user.id)
    end
  end

  # Any signed-in user can submit to an open CFP, no chapter needed. Speakers see
  # only their own proposals. They edit while still submitted and the CFP is
  # open, and can withdraw (even once accepted) until the event starts.
  def talk_proposal_abilities(user)
    reviewer_abilities(user)
    speaker_abilities(user)
  end

  # Speakers: their own proposals, and the photo once accepted
  def speaker_abilities(user)
    can :create, TalkProposal do |proposal|
      proposal.user_id == user.id && proposal.event&.cfp_open?
    end
    can :read, TalkProposal, user_id: user.id
    can :update, TalkProposal do |proposal|
      proposal.user_id == user.id && proposal.editable?
    end
    can :withdraw, TalkProposal do |proposal|
      proposal.user_id == user.id && proposal.withdrawable?
    end
    can :update_photo, TalkProposal do |proposal|
      proposal.user_id == user.id && proposal.photo_editable?
    end
  end

  # Reviewers: admins of the event's chapter review meetup and workshop proposals.
  # Conference proposals are reviewed by organization admins only (via :manage).
  def reviewer_abilities(user)
    administered_chapter_ids = user.administered_chapter_ids
    return if administered_chapter_ids.empty?

    reviewed_events = { chapter_id: administered_chapter_ids, event_type: CHAPTER_REVIEWED_EVENT_TYPES }
    can %i[read review], TalkProposal, event: reviewed_events
    # The events whose proposals they review (the "Review talks" inbox)
    can :review_proposals, Event, reviewed_events
  end
end
