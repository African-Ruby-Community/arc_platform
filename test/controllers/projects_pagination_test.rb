# frozen_string_literal: true

require 'test_helper'

class ProjectsPaginationTest < ActionDispatch::IntegrationTest
  setup do
    chapter = chapters(:one)
    12.times { |i| Project.create!(name: "Paged #{i}", description: 'A project', chapter:, start_date: Date.current) }
  end

  test 'projects are shown nine at a time, and the search is kept between pages' do
    get projects_path, params: { query: 'Paged' }

    assert_select 'nav.pagy a[href*="page=2"][href*="query=Paged"]'
    get projects_path, params: { query: 'Paged', page: 2 }
    assert_select 'nav.pagy a[aria-current="page"]', text: '2'
  end

  test 'a page that does not exist, or a strange search, still gets a page' do
    get projects_path, params: { page: 99 }
    assert_response :success

    get projects_path, params: { query: 'Paged', x: '"><script>alert(1)</script>' }
    assert_no_match '<script>alert(1)', response.body
  end
end
