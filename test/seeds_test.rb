# frozen_string_literal: true

require 'test_helper'

# bin/setup loads these for new contributors, so a broken one stops them
class SeedsTest < ActiveSupport::TestCase
  test 'the sample data loads, and can be loaded again' do
    2.times { Rails.application.load_seed }

    assert User.exists?(email: 'john.doe@example.com', role: :member)
    assert User.exists?(email: 'admin@example.com', role: :organization_admin)
  end
end
