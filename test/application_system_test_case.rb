# frozen_string_literal: true

require 'test_helper'

# Chrome 158+ rejects the wildcard origin Capybara 3.40 (latest) sends when it
# resets the browser between tests ("* is not a valid URL"). Fall back to
# clearing all cookies, which is what the sessions in these tests rely on (not
# manage.delete_all_cookies: the browser is on a blank page by then, and that
# only deletes the current page's).
# TODO: remove once Capybara ships a fix for this (upstream reset_session! still
# sends the wildcard origin as of Capybara 3.40).
module ChromeStorageResetFix
  def execute_cdp(cmd, **args)
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == 'Storage.clearDataForOrigin' && args[:origin] == '*'

    super('Network.clearBrowserCookies')
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageResetFix)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  if ENV['CAPYBARA_SERVER_PORT']
    served_by host: 'rails-app', port: ENV['CAPYBARA_SERVER_PORT']

    driven_by :selenium, using: :headless_chrome, screen_size: [1400, 1400], options: {
      browser: :remote,
      url: "http://#{ENV.fetch('SELENIUM_HOST', nil)}:4444"
    }
  else
    driven_by :selenium, using: :headless_chrome, screen_size: [1400, 1400]
  end
end
