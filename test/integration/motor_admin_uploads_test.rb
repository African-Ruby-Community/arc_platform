# frozen_string_literal: true

require 'test_helper'

# Images attached in the admin (/admin): see config/initializers/motor_admin.rb
class MotorAdminUploadsTest < ActionDispatch::IntegrationTest
  setup { sign_in users(:organization_admin) }

  test 'a chapter is created with an image' do
    assert_difference('Chapter.count') do
      post '/admin/api/data/chapters', params: { data: { name: 'Kisumu', location: 'Kisumu', description: 'Ruby by the lake',
                                                         country_id: countries(:one).id, image: } }, as: :json
    end
    assert_response :success
    assert_same_file Chapter.find_by!(name: 'Kisumu').image
  end

  test 'an image is added to an existing chapter' do
    chapter = chapters(:one).tap { |record| record.update!(country: countries(:one)) }
    put "/admin/api/data/chapters/#{chapter.id}", params: { data: { image: } }, as: :json

    assert_response :success
    assert_same_file chapter.reload.image
  end

  private

  # As the admin's page sends it: each byte of the file as one character
  def image
    { filename: 'speaker.jpg', io: file_fixture('speaker.jpg').binread.force_encoding('ISO-8859-1').encode('UTF-8') }
  end

  def assert_same_file(attachment)
    assert_predicate attachment, :attached?
    assert_equal file_fixture('speaker.jpg').binread, attachment.download
    assert_equal 'image/jpeg', attachment.content_type
  end
end
