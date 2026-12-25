# frozen_string_literal: true

# Configuration for rack-attack to prevent spam and brute force attacks
class Rack::Attack
  # Disable Rack::Attack in test environment to avoid interfering with specs
  Rack::Attack.enabled = !Rails.env.test?

  ### Configure Cache ###
  # Counted in memory: the site is one Puma process, and a deploy only resets the
  # counts. With more processes or servers, each would count on its own, so use a
  # shared store then.
  Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new(size: 16.megabytes)

  # Whether this submits a form to the path. Rails also answers /path.html, so
  # that counts too.
  def self.submits_to?(req, path)
    req.post? && req.path.match?(%r{\A#{Regexp.escape(path)}(\.[^/]*)?\z})
  end

  ### Throttle Spammy Clients ###
  # Throttle all requests by IP (60 requests per minute)
  # Key: "rack::attack:#{Time.now.to_i/:period}:req/ip:#{req.ip}"
  throttle('req/ip', limit: 300, period: 5.minutes) do |req|
    # The ticketing site's webhook has its own limit, in its controller
    req.ip unless req.path == '/webhooks/ticketing'
  end

  ### Prevent Brute-Force Login Attacks ###
  # Throttle POST requests to /users/sign_in by IP address
  # Key: "rack::attack:#{Time.now.to_i/:period}:logins/ip:#{req.ip}"
  throttle('logins/ip', limit: 5, period: 20.seconds) do |req|
    if submits_to?(req, '/users/sign_in')
      req.ip
    end
  end

  # Throttle POST requests to /users/sign_in by email param
  # Key: "rack::attack:#{Time.now.to_i/:period}:logins/email:#{normalized_email}"
  throttle('logins/email', limit: 5, period: 20.seconds) do |req|
    if submits_to?(req, '/users/sign_in')
      # Only the email, never the password. As a digest, so it's short and the
      # address isn't kept.
      user = req.params['user']
      email = user['email'].to_s.downcase.gsub(/\s+/, '') if user.is_a?(Hash)
      Digest::SHA256.hexdigest(email) if email.present?
    end
  end

  ### Prevent Registration Spam ###
  # Throttle POST requests to /users by IP address. Kept generous: at meetups and
  # conferences everyone signs up from the venue Wi-Fi behind one public IP, and
  # Turnstile already stops bots.
  throttle('registrations/ip', limit: 20, period: 1.hour) do |req|
    if submits_to?(req, '/users')
      req.ip
    end
  end

  ### Prevent Password Reset Spam ###
  # Throttle POST requests to /users/password by IP
  throttle('password_resets/ip', limit: 5, period: 20.minutes) do |req|
    if submits_to?(req, '/users/password')
      req.ip
    end
  end

  ### Talk proposal spam ###
  # Per signed-in user (Warden runs before Rack::Attack), falling back to IP
  throttle('talk_proposals/user', limit: 10, period: 1.hour) do |req|
    if req.post? && req.path.match?(%r{\A/events/[^/]+/talk_proposals(\.[^/]*)?\z})
      user_id = req.env['warden']&.user(:user)&.id
      user_id ? "user:#{user_id}" : req.ip
    end
  end

  ### Custom Blocklist ###
  # Block suspicious requests for '/etc/password' or wordpress specific paths.
  blocklist('fail2ban pentesters') do |req|
    # Block suspicious requests
    req.path.include?('/etc/password') ||
    req.path.include?('wp-admin') ||
    req.path.include?('wp-login')
  end

  ### Custom Throttle Response ###
  # Friendly, translated page instead of a bare HTML string.
  self.throttled_responder = lambda do |request|
    locale = [request.params['locale'], request.env['HTTP_ACCEPT_LANGUAGE'].to_s[0, 2]]
             .find { |l| l.present? && I18n.available_locales.include?(l.to_sym) } || I18n.default_locale
    body = I18n.with_locale(locale) do
      ApplicationController.render(template: 'errors/too_many_requests', layout: false)
    end
    match_data = request.env['rack.attack.match_data'] || {}
    retry_after = match_data[:period].to_i - (Time.now.to_i % match_data[:period].to_i) if match_data[:period]

    headers = { 'Content-Type' => 'text/html; charset=utf-8' }
    headers['Retry-After'] = retry_after.to_s if retry_after
    [429, headers, [body]]
  end
end
