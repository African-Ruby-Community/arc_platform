# frozen_string_literal: true

require 'application_system_test_case'

# Chapters are managed in /admin; the public pages are index (filterable by
# country) and show.
class ChaptersTest < ApplicationSystemTestCase
  setup do
    @kenya = countries(:one)
    @rwanda = countries(:two)
    @nairuby = chapters(:one).tap { |chapter| chapter.update!(country: @kenya) }
    @kigali = chapters(:two).tap { |chapter| chapter.update!(country: @rwanda) }
  end

  test 'visiting the index shows the default country chapters' do
    visit chapters_url

    assert_selector 'h1', text: 'Chapters'
    assert_text @nairuby.name
    assert_no_text @kigali.name
  end

  test 'filtering chapters by country' do
    visit chapters_url(country: @rwanda.id)

    assert_text @kigali.name
    assert_no_text @nairuby.name
  end

  test 'choosing All Countries shows every chapter' do
    visit chapters_url
    assert_no_text @kigali.name

    find('.dropdown label', text: @kenya.name).click
    click_on 'All Countries'

    assert_text @nairuby.name
    assert_text @kigali.name
  end

  test 'clicking a chapter card opens the chapter page' do
    visit chapters_url

    find("#card_chapter_#{@nairuby.id}").click

    assert_current_path chapter_path(@nairuby)
    assert_selector 'h1', text: @nairuby.name
  end

  test 'showing a chapter' do
    visit chapter_url(@nairuby)

    assert_selector 'h1', text: @nairuby.name
    assert_text events(:published_upcoming).title
  end
end
