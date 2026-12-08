# frozen_string_literal: true

require 'test_helper'

class TalkProposalMailerTest < ActionMailer::TestCase
  test 'submitted confirmation goes to the speaker' do
    speaker = create_test_user(email: 'mail-speaker@example.com', name: 'Wanjiru')
    proposal = create_proposal(event: open_cfp_event, user: speaker, title: 'Hotwire tips')

    mail = TalkProposalMailer.with(proposal: proposal).submitted

    assert_equal ['mail-speaker@example.com'], mail.to
    assert_equal I18n.t('talk_proposal_mailer.submitted.subject', event: proposal.event.title), mail.subject
    assert_match 'Wanjiru', mail.text_part.body.to_s
    assert_match 'Hotwire tips', mail.html_part.body.to_s
    assert_match "/talk_proposals/#{proposal.id}", mail.text_part.body.to_s
  end

  test 'a failing mail provider does not raise' do
    proposal = create_proposal(event: open_cfp_event, user: create_test_user(email: 'fail@example.com'))
    delivery = TalkProposalMailer.with(proposal: proposal).submitted
    ActionMailer::MessageDelivery.any_instance.stubs(:deliver_now).raises(Net::SMTPServerBusy, 'provider down')

    assert_not TalkProposalMailer.deliver_safely(delivery)
  end

  test 'status change email includes the decision and note' do
    speaker = create_test_user(email: 'decided@example.com', name: 'Amani')
    proposal = create_proposal(event: open_cfp_event, user: speaker, title: 'Kamal deploys')
    proposal.update!(status: 'accepted', decision_note: 'Loved it')

    mail = TalkProposalMailer.with(proposal: proposal).status_changed

    assert_equal ['decided@example.com'], mail.to
    assert_match I18n.t('talk_proposals.statuses.accepted'), mail.subject
    assert_match 'Loved it', mail.text_part.body.to_s
    assert_match 'Kamal deploys', mail.html_part.body.to_s
  end
end
