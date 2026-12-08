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
end
