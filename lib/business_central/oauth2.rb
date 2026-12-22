# frozen_string_literal: true

module BusinessCentral
  class OAuth2
    attr_reader :application_id, :secret_key, :oauth2_login_url

    def initialize(application_id:, secret_key:, login_url:)
      @application_id = application_id
      @secret_key = secret_key
      @oauth2_login_url = login_url
    end

    def authorize(params = {}, oauth_authorize_callback: '')
      uri = oauth2_uri('authorize')
      query = { client_id: application_id, response_type: 'code' }.merge(params)
      query[:redirect_uri] = oauth_authorize_callback
      uri.query = URI.encode_www_form(URI.decode_www_form(uri.query) + query.to_a)
      uri.to_s
    end

    def request_token(code = '', oauth_token_callback: '')
      exchange_token(
        grant_type: 'authorization_code', 
        code: code,
        redirect_uri: oauth_token_callback
      )
    end

    def authorize_from_token(token: '', refresh_token: '', expires_at: nil, expires_in: nil)
      AccessToken.new(
        self,
        token,
        refresh_token: refresh_token,
        expires_at: expires_at,
        expires_in: expires_in
      )
    end

    def refresh_token(token)
      exchange_token(grant_type: 'refresh_token', refresh_token: token)
    end

    private

    def oauth2_uri(endpoint)
      uri = URI.parse("#{oauth2_login_url.sub(%r{/+$}, '')}/oauth2/#{endpoint}")
      uri.query = URI.encode_www_form(resource: 'https://api.businesscentral.dynamics.com')
      uri
    end

    def exchange_token(params)
      data = parse_token_response(fetch_token(params))
      AccessToken.new(self, data['access_token'],
                      refresh_token: data['refresh_token'] || params[:refresh_token],
                      expires_at: data['expires_at'], expires_in: data['expires_in'],
                      params: data)
    end

    def fetch_token(params)
      uri = oauth2_uri('token')
      request = Net::HTTP::Post.new(uri)
      request['Accept'] = 'application/json'
      request.set_form_data(params.merge(client_id: application_id, client_secret: secret_key))
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https') do |http|
        http.request(request)
      end
    end

    def parse_token_response(response)
      data = JSON.parse(response.body)
      raise ApiException, 'Invalid token response' unless data.is_a?(Hash)
      handle_error(data, response.body) unless response.is_a?(Net::HTTPSuccess) && !data['error']
      token = data['access_token']
      unless token.is_a?(String) && !token.empty?
        raise ApiException, 'Token response is missing an access token'
      end

      data
    rescue JSON::ParserError
      raise ApiException, 'Invalid JSON in token response'
    end

    def handle_error(data, body)
      message = data['error_description'] || body
      case data['error']
      when 'invalid_client'
        raise InvalidClientException
      when 'invalid_grant'
        raise InvalidGrantException, message
      end
      raise ApiException, message
    end
  end
end
