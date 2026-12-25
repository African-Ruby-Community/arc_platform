# frozen_string_literal: true

# Takes people's details out of the error reports sent to Sentry. It adds a
# failed job's arguments to them, which can hold names and email addresses, and
# database and mail server errors quote the address they're about.
module ErrorReportPrivacy
  EMAIL = /[^\s@<>()"',;:=]+@[^\s@<>()"',;:=]+/

  def self.clean(event)
    event.extra = event.extra.except(:arguments, 'arguments')
    exceptions = event.exception ? event.exception.values : [] # not a hash's
    exceptions.each { |exception| exception.value = exception.value&.gsub(EMAIL, '[EMAIL]') }
    event
  end
end
