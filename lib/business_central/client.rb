# frozen_string_literal: true

module BusinessCentral
  class Client
    using Refinements::Strings

    include BusinessCentral::Object::ObjectHelper

    DEFAULT_LOGIN_URL = 'https://login.microsoftonline.com/common'

    DEFAULT_URL = 'https://api.businesscentral.dynamics.com/v2.0/production/api/v1.0'

    attr_reader :username,
                :password,
                :application_id,
                :secret_key,
                :url,
                :web_service_url,
                :oauth2_login_url,
                :oauth2_access_token,
                :default_company_id,
                :debug

    alias access_token oauth2_access_token

    def initialize(options = {})
      opts = options.dup
      @username = opts.delete(:username)
      @password = opts.delete(:password)
      @url = opts.delete(:url) || DEFAULT_URL
      @web_service_url = opts.delete(:web_service_url)
      @application_id = opts.delete(:application_id)
      @secret_key = opts.delete(:secret_key)
      @oauth2_login_url = opts.delete(:oauth2_login_url) || DEFAULT_LOGIN_URL
      @default_company_id = opts.delete(:default_company_id)
      @debug = opts.delete(:debug) || false
    end

    def authorize(params = {}, oauth_authorize_callback: '')
      oauth2_client.authorize(params, oauth_authorize_callback: oauth_authorize_callback)
    end

    def request_token(code = '', oauth_token_callback: '')
      oauth2_client.request_token(code, oauth_token_callback: oauth_token_callback)
    end

    def authorize_from_token(token: '', refresh_token: '', expires_at: nil, expires_in: nil)
      @oauth2_access_token = oauth2_client.authorize_from_token(
        token: token, refresh_token: refresh_token, expires_at: expires_at, expires_in: expires_in
      )
    end

    def refresh_token
      @oauth2_access_token = @oauth2_access_token.refresh!
    end

    def web_service
      @web_service ||= BusinessCentral::WebService.new(client: self, url: web_service_url)
    end

    private

    def oauth2_client
      @oauth2_client ||= OAuth2.new(
        application_id: application_id,
        secret_key: secret_key,
        login_url: oauth2_login_url
      )
    end
  end
end
