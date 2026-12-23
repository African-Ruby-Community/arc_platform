# frozen_string_literal: true

# A web address that is safe to link to: the whole value is an http(s) URL with
# a host. URI.regexp alone isn't enough: it also matches a URL found inside
# "javascript:alert('http://x')".
class HttpUrlValidator < ActiveModel::EachValidator
  def validate_each(record, attribute, value)
    record.errors.add(attribute, :invalid_url) unless self.class.http_url?(value)
  end

  def self.http_url?(value)
    return false if value.to_s.match?(/[[:space:]]/)

    uri = URI.parse(value.to_s)
    uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    false
  end
end
