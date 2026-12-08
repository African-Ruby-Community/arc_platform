# frozen_string_literal: true

require 'application_system_test_case'

class LearningMaterialsTest < ApplicationSystemTestCase
  test 'view learning materials index and filter by query and level' do
    LearningMaterial.create!(title: 'Ruby Basics', level: :beginner, link: 'https://ruby-lang.org',
                             thumbnail: 'https://example.com/a.png')
    LearningMaterial.create!(title: 'Rails Advanced', level: :expert, link: 'https://rubyonrails.org',
                             thumbnail: 'https://example.com/b.png', featured: true)

    visit learning_materials_path

    assert_selector 'h1', text: 'Learning Materials'
    assert_text 'Ruby Basics'

    # The search bar is hidden for now; the filters still work through the URL
    visit learning_materials_path(q: 'Rails', level: 'expert')

    assert_text 'Rails Advanced'
    assert_no_text 'Ruby Basics'
  end
end
