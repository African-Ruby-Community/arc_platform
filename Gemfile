# frozen_string_literal: true

source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

ruby '3.4.13'

gem 'active_storage_validations', '~> 1.0' # Active Storage gems for validating attachments https://github.com/igorkasyanchuk/active_storage_validations
gem 'aws-sdk-s3', '~> 1.208', require: false # Official AWS Ruby gem for Amazon S3
gem 'bootsnap', require: false # Reduces boot times through caching; required in config/boot.rb
gem 'cancancan', '~> 3.4' # Authorization library which restricts what resources a given user is allowed to access
gem 'devise' # Devise 4.0 works with Rails 4.1 onwards.
gem 'geocoder', '~> 1.8' # Complete geocoding solution for Ruby
gem 'tailwindcss-rails' # Use Tailwind via Rails asset pipeline
# OAuth integration
gem 'omniauth'
gem 'omniauth-github'
gem 'omniauth-rails_csrf_protection'
# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
gem 'image_processing', '~> 2.3'
gem 'invisible_captcha' # Spam protection solution [https://github.com/markets/invisible_captcha]
gem 'jbuilder' # Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem 'jsbundling-rails' # Bundle and transpile JavaScript [https://github.com/rails/jsbundling-rails]
gem 'mini_magick', '~> 4.12'
gem 'ruby-vips', '~> 2.3' # what makes the variants: image_processing 2 no longer brings it in
# Motor Admin allows you to deploy a no-code admin panel for your application in less than a minute
gem 'motor-admin', '>= 0.4.30'
gem 'pg', '~> 1.5' # Use postgresql as the database for Active Record
gem 'premailer-rails', '~> 1.12' # This gem is a drop in solution for styling HTML emails with CSS
gem 'puma', '~> 7.2' # Use the Puma web server [https://github.com/puma/puma]
gem 'rails', '~> 8.1.4.1' # Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem 'rotp', '~> 6.3' # Codes for two-step sign-in
gem 'rqrcode', '~> 3.1' # and the QR code to set it up
# Pagination
gem 'pagy', '~> 9.4.0'
# gem 'kaminari'
# gem 'kaminari-tailwind'
gem 'redis', '~> 6.1' # Use Redis adapter to run Action Cable in production
# An ActionMailer adapter to send email using SendGrid's HTTPS Web API (instead of SMTP).
gem 'rack-attack', '>= 6.7' # Rack middleware for blocking & throttling abusive requests (Rack 3 compatible)
# gem 'sendgrid-actionmailer', '~> 3.2'
gem 'brevo'
gem 'simple_form', '~> 5.3' # Gem to pimp up forms
gem 'sitemap_generator' # A dynamic sitemap generator gem for the Ruby on Rails framework
gem 'solid_queue', '~> 1.7' # Database-backed Active Job queue and scheduler, no Redis needed [https://github.com/rails/solid_queue]
gem 'sprockets-rails', '>= 3.5' # The original asset pipeline for Rails [https://github.com/rails/sprockets-rails]
gem 'stimulus-rails', '>= 1.3' # Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem 'turbo-rails', '>= 2.0' # Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem 'rails_cloudflare_turnstile'
gem 'tzinfo-data', platforms: %i[windows jruby]

# Error monitoring
# https://docs.sentry.io/platforms/ruby/guides/rails/
# sentry-rails brings Rails integration; sentry-ruby is the core SDK
gem 'sentry-rails'
gem 'sentry-ruby'

# gem "kredis" # Use Kredis to get higher-level data types in Redis [https://github.com/rails/kredis]
# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"
# gem "sassc-rails" # Use Sass to process CSS

group :development, :test do
  gem 'brakeman', require: false # Static security checks, run in CI
  gem 'bundler-audit', require: false # Known vulnerabilities in gems, run in CI
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem 'debug', '~> 1.10.0', platforms: %i[mri windows]
  gem 'rubocop', '~> 1.79.2', require: false
  gem 'rubocop-performance', '~> 1.25.0', require: false
  gem 'rubocop-rails', '~> 2.30.3', require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]

  # Add speed badges [https://github.com/MiniProfiler/rack-mini-profiler]
  # gem "rack-mini-profiler"

  # Speed up commands on slow machines / big apps [https://github.com/rails/spring]
  # gem "spring"

  # Capistrano - deployment gems
  gem 'capistrano', '~> 3.19'
  gem 'capistrano-asdf'
  gem 'capistrano-passenger', '~> 0.2.0'
  gem 'capistrano-rails', '~> 1.4'
  gem 'capistrano-sidekiq'
  gem 'capistrano-webpacker-precompile', require: false
  gem 'dockerfile-rails', '>= 1.2'
  gem 'letter_opener'
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem 'capybara'
  gem 'faker', '~> 3.1'
  gem 'mocha'
  gem 'selenium-webdriver'
  gem 'simplecov', require: false # Code coverage analysis tool for ruby
end
