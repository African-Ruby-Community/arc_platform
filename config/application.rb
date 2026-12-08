require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module ArcPlatform
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # Most members are in East Africa: "today", "this week" and timestamps not
    # tied to an event use Nairobi time. Event times use each event's own zone.
    config.time_zone = 'Africa/Nairobi'
    # config.eager_load_paths << Rails.root.join("extras")
    
    # Set default locale to English
    config.i18n.default_locale = :en
    
    # Available locales for the application
    config.i18n.available_locales = [:en, :sw, :fr]
    
    # Load all locale files in config/locales/
    config.i18n.load_path += Dir[Rails.root.join('config', 'locales', '**', '*.{rb,yml}')]
  end
end
