# frozen_string_literal: true

require 'test_helper'

class ValidatesImageTest < ActiveSupport::TestCase
  IMAGES = { Event => :image, Chapter => :image, Project => :image, Company => :logo, Speaker => :photo }.freeze

  def file(name, content_type)
    { io: file_fixture(name).open, filename: name, content_type: }
  end

  test 'photos are accepted; other files and SVG, even posing as a PNG, are not' do
    IMAGES.each do |model, name|
      assert_empty errors_for(model, name, file('speaker.jpg', 'image/jpeg')), model.name
      assert_not_empty errors_for(model, name, file('not_an_image.txt', 'text/plain')), model.name
      svg = { io: StringIO.new('<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>'), filename: 'x.png', content_type: 'image/png' }
      assert_not_empty errors_for(model, name, svg), model.name
    end
  end

  test 'a record with an older image can still be edited' do
    company = companies(:one)
    old_image = ActiveStorage::Blob.create_and_upload!(**file('not_an_image.txt', 'text/plain'))
    ActiveStorage::Attachment.create!(name: 'logo', record: company, blob: old_image)
    assert company.class.find(company.id).update(city: 'Nairobi')
  end

  private

  def errors_for(model, name, attachable)
    record = model.new
    record.public_send(name).attach(attachable)
    record.validate
    record.errors[name]
  end
end
