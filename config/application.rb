require_relative 'boot'

# Rails 7.0 は Logger が読み込み済みであることを前提としている。
# Bundler が選んだ版の logger を使うため、boot の後で読み込む
require 'logger'

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "action_cable/engine"
require "sprockets/railtie"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Myportfolio
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 7.0
    # 7.0 のデフォルトは :vips だが、既存環境は ImageMagick (mini_magick) を使用
    config.active_storage.variant_processor = :mini_magick

    # Settings in config/environments/* take precedence over those specified here.
    # Application configuration can go into files in config/initializers
    # -- all .rb files in that directory are automatically loaded after loading
    # the framework and any gems in your application.

    # Don't generate system test files.
    config.generators.system_tests = nil
    # 日本語化
    config.i18n.default_locale = :ja
    # setting asset pipeline on heroku
    config.assets.initialize_on_precompile = false
    config.generators do |g|
      g.test_frameword :rspec,
      view_specs: false,
      helper_specs: false,
      routing_specs: false
    end
  end
end
