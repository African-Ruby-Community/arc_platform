# frozen_string_literal: true

require 'test_helper'

class HttpUrlValidatorTest < ActiveSupport::TestCase
  test 'only whole http and https addresses' do
    ['https://example.com', 'http://example.com/a?b=c#d', 'HTTPS://EXAMPLE.COM'].each do |url|
      assert HttpUrlValidator.http_url?(url), url
    end
    ["javascript:alert('http://example.com')", "javascript:alert(1)//\nhttp://example.com", 'data:text/html,x', 'example.com',
     'https://', 'ftp://example.com', ' https://example.com', nil].each do |url|
      assert_not HttpUrlValidator.http_url?(url), url.inspect
    end
  end

  test 'companies, projects and learning materials use it' do
    { Company => %i[website_url careers_url], Project => %i[preview_link git_link], LearningMaterial => %i[link thumbnail] }.each do |model, attributes|
      record = model.new(attributes.index_with("javascript:alert('http://example.com')"))
      record.validate
      attributes.each { |attribute| assert record.errors.of_kind?(attribute, :invalid_url), "#{model}##{attribute}" }
    end
  end
end
