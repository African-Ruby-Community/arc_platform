# frozen_string_literal: true

require 'application_system_test_case'

class TalkProposalsTest < ApplicationSystemTestCase
  test 'a signed-in user submits a talk, then edits and withdraws it' do
    event = open_cfp_event
    sign_in create_test_user(email: 'system-speaker@example.com')

    visit event_path(event)
    click_on I18n.t('talk_proposals.cfp.submit')

    fill_in I18n.t('talk_proposals.form.title'), with: 'Pattern matching in practice'
    fill_in I18n.t('talk_proposals.form.abstract'), with: 'Real-world uses of pattern matching.'
    select I18n.t('talk_proposals.formats.talk'), from: I18n.t('talk_proposals.form.format')
    select I18n.t('talk_proposals.levels.beginner'), from: I18n.t('talk_proposals.form.level')
    select I18n.t('talk_proposals.deliveries.online'), from: I18n.t('talk_proposals.form.delivery')
    fill_in I18n.t('talk_proposals.form.speaker_bio'), with: 'Rubyist.'
    fill_in I18n.t('talk_proposals.form.whatsapp_number'), with: '+254 712 345 678'
    click_on I18n.t('talk_proposals.new.submit')

    assert_text I18n.t('talk_proposals.flash.submitted')
    assert_text '+254712345678'
    assert_text I18n.t('talk_proposals.statuses.submitted')

    click_on I18n.t('talk_proposals.show.edit')
    fill_in I18n.t('talk_proposals.form.title'), with: 'Pattern matching, for real'
    click_on I18n.t('talk_proposals.edit.submit')
    assert_text 'Pattern matching, for real'

    accept_confirm { click_on I18n.t('talk_proposals.show.withdraw') }
    assert_text I18n.t('talk_proposals.flash.withdrawn')
    assert_text I18n.t('talk_proposals.statuses.withdrawn')
  end
end
