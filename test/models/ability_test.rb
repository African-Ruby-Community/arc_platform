# frozen_string_literal: true

require 'test_helper'

class AbilityTest < ActiveSupport::TestCase
  setup do
    @chapter_one_event = events(:published_upcoming) # chapter one, published
    @chapter_two_draft = events(:draft_event)        # chapter two, draft
  end

  test 'guest can read published events only' do
    ability = Ability.new(nil)

    assert ability.can?(:read, @chapter_one_event)
    assert ability.cannot?(:read, @chapter_two_draft)
    assert ability.cannot?(:create, Event)
    assert ability.cannot?(:update, @chapter_one_event)
    assert ability.cannot?(:destroy, @chapter_one_event)
  end

  test 'regular chapter member cannot manage events in their own chapter' do
    ability = Ability.new(users(:member))

    assert ability.can?(:read, @chapter_one_event)
    assert ability.cannot?(:read, @chapter_two_draft)
    assert ability.cannot?(:create, Event)
    assert ability.cannot?(:update, @chapter_one_event)
    assert ability.cannot?(:destroy, @chapter_one_event)
  end

  test 'chapter admin manages events only in chapters they administer' do
    ability = Ability.new(users(:chapter_admin))

    assert ability.can?(:create, Event)
    assert ability.can?(:create, Event.new(chapter: chapters(:one)))
    assert ability.can?(:update, @chapter_one_event)
    assert ability.can?(:destroy, @chapter_one_event)
    assert ability.can?(:read, events(:archived_event).tap { |e| e.chapter = chapters(:one) })

    # Plain member of chapter two
    assert ability.cannot?(:create, Event.new(chapter: chapters(:two)))
    assert ability.cannot?(:read, @chapter_two_draft)
    assert ability.cannot?(:update, @chapter_two_draft)
    assert ability.cannot?(:destroy, @chapter_two_draft)
  end

  test 'chapter admin rule works with accessible_by' do
    ability = Ability.new(users(:chapter_admin))

    updatable = Event.accessible_by(ability, :update)
    assert_includes updatable, @chapter_one_event
    assert_not_includes updatable, @chapter_two_draft
  end

  test 'organization admin can manage everything' do
    ability = Ability.new(users(:organization_admin))

    assert ability.can?(:manage, :all)
    assert ability.can?(:update, @chapter_two_draft)
    assert ability.can?(:destroy, @chapter_one_event)
  end

  # --- Talk proposals ---

  test 'any signed-in user can submit to an open CFP, without a chapter' do
    user = create_test_user(email: 'nochapter@example.com')
    ability = Ability.new(user)
    event = open_cfp_event

    assert ability.can?(:create, TalkProposal.new(event: event, user: user))
    assert ability.cannot?(:create, TalkProposal.new(event: events(:published_upcoming), user: user)), 'no CFP'
    assert Ability.new(nil).cannot?(:create, TalkProposal.new(event: event))
  end

  test 'speakers only read, edit and withdraw their own proposals' do
    speaker = create_test_user(email: 'own@example.com')
    other = create_test_user(email: 'other-speaker@example.com')
    proposal = create_proposal(event: open_cfp_event, user: speaker)

    assert Ability.new(speaker).can?(:read, proposal)
    assert Ability.new(speaker).can?(:update, proposal)
    assert Ability.new(speaker).can?(:withdraw, proposal)

    assert Ability.new(other).cannot?(:read, proposal)
    assert Ability.new(other).cannot?(:update, proposal)
    assert Ability.new(users(:member)).cannot?(:read, proposal), 'plain chapter members are not reviewers'
  end

  test 'speakers cannot edit after the CFP closes or once withdrawn' do
    speaker = create_test_user(email: 'late@example.com')
    proposal = create_proposal(event: open_cfp_event, user: speaker)

    travel_to(proposal.event.cfp_closes_at + 1.minute) do
      assert Ability.new(speaker).cannot?(:update, proposal)
      assert Ability.new(speaker).can?(:read, proposal)
      assert Ability.new(speaker).can?(:withdraw, proposal), 'can still pull out after the CFP closes'
    end

    proposal.update!(status: 'accepted')
    assert Ability.new(speaker).cannot?(:update, proposal)
    assert Ability.new(speaker).can?(:withdraw, proposal)

    proposal.withdraw!
    assert Ability.new(speaker).cannot?(:withdraw, proposal)
  end

  test 'chapter admins review proposals for their chapters only' do
    speaker = create_test_user(email: 'reviewed@example.com')
    mine = create_proposal(event: open_cfp_event(chapter: chapters(:one)), user: speaker)
    other = create_proposal(event: open_cfp_event(chapter: chapters(:two)), user: speaker)
    ability = Ability.new(users(:chapter_admin))

    assert ability.can?(:review, mine)
    assert ability.can?(:read, mine)
    assert ability.cannot?(:review, other)
    assert ability.cannot?(:read, other)
    assert_equal [mine], TalkProposal.accessible_by(ability, :review).to_a
    assert Ability.new(users(:organization_admin)).can?(:review, other)
  end

  test 'only organization admins review conference proposals' do
    conference = create_proposal(event: open_cfp_event(event_type: 'conference'), user: create_test_user(email: 'conf@example.com'))
    workshop = create_proposal(event: open_cfp_event(event_type: 'workshop'), user: conference.user)
    ability = Ability.new(users(:chapter_admin)) # admin of the host chapter

    assert ability.cannot?(:review, conference)
    assert ability.cannot?(:read, conference)
    assert ability.can?(:review, workshop)
    assert_not_includes TalkProposal.accessible_by(ability, :review), conference
    assert Ability.new(users(:organization_admin)).can?(:review, conference)
  end

  test 'review inbox: chapter admins review proposals for their chapter meetups and workshops only' do
    ability = Ability.new(users(:chapter_admin)) # admin of chapter one
    meetup = events(:published_upcoming)        # chapter one meetup
    conference = events(:upcoming_conference)   # chapter one conference
    other_chapter = events(:draft_event)        # chapter two workshop

    assert ability.can?(:review_proposals, Event)
    assert ability.can?(:review_proposals, meetup)
    assert ability.cannot?(:review_proposals, conference)
    assert ability.cannot?(:review_proposals, other_chapter)
    assert_includes Event.accessible_by(ability, :review_proposals), meetup
    assert_not_includes Event.accessible_by(ability, :review_proposals), conference

    assert Ability.new(users(:member)).cannot?(:review_proposals, Event)
    assert Ability.new(nil).cannot?(:review_proposals, Event)
    assert Ability.new(users(:organization_admin)).can?(:review_proposals, conference)
  end

  test 'member profiles: public ones for signed-in users, private ones for the owner and org admins' do
    public_member = users(:member) # profile_public: true
    private_member = users(:chapter_admin) # profile_public: false

    guest = Ability.new(nil)
    assert guest.cannot?(:read, public_member)
    assert guest.cannot?(:read, private_member)

    other = User.create!(name: 'Other Member', email: 'other-member@example.com', password: 'password-1234')
    signed_in = Ability.new(other)
    assert signed_in.can?(:read, public_member)
    assert signed_in.cannot?(:read, private_member)

    assert Ability.new(private_member).can?(:read, private_member)
    assert Ability.new(users(:organization_admin)).can?(:read, private_member)
    # Works as a query too: public profiles plus your own
    readable = User.accessible_by(Ability.new(private_member))
    assert_includes readable, public_member
    assert_includes readable, private_member
    assert_not_includes readable, users(:organization_admin)
  end
end
