# frozen_string_literal: true

require 'test_helper'

class ChaptersHelperTest < ActionView::TestCase
  test 'the Telegram link follows its feature flag without a restart' do
    flag = FeatureFlag.find_or_create_by!(name: 'telegram')
    [true, false].each do |enabled|
      flag.update!(enabled:)
      telegram = socials.find { |social| social[:alt_key] == 'social_media.telegram' }
      assert_equal enabled, telegram[:show]
    end
    assert(socials.find { |social| social[:alt_key] == 'social_media.x' }[:show])
  end
end
