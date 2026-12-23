require_relative 'boot'
require 'rails'
require 'action_controller/railtie'
require 'rails/test_unit/railtie'
require 'business_central'
require 'securerandom'

module BusinessCentralDemo
  class Application < Rails::Application
    config.load_defaults 7.2
    config.eager_load = false
    config.secret_key_base = ENV.fetch('SECRET_KEY_BASE') { SecureRandom.hex(64) }
    config.cache_store = :memory_store, { size: 16 * 1024 * 1024 }
    config.session_store :cache_store, key: '_business_central_demo',
                                       expire_after: 3600, same_site: :lax, httponly: true
    config.filter_parameters += %i[code state token access_token refresh_token client_secret]
    config.action_controller.allow_forgery_protection = !Rails.env.test?
    config.hosts += ['localhost', '127.0.0.1', 'www.example.com']
  end
end
