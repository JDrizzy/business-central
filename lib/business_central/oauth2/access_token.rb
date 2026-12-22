# frozen_string_literal: true

module BusinessCentral
  class OAuth2
    class AccessToken
      attr_reader :token, :refresh_token, :expires_at, :expires_in, :params

      def initialize(oauth2_client, token, options = {})
        @oauth2_client = oauth2_client
        @token = token
        @refresh_token = options[:refresh_token]
        @expires_in = options[:expires_in]&.to_i
        @expires_at = if options[:expires_at]
                        options[:expires_at].to_i
                      elsif @expires_in
                        Time.now.to_i + @expires_in
                      end
        @params = (options[:params] || {}).reject do |key, _value|
          %w[access_token refresh_token expires_at expires_in].include?(key)
        end
      end

      def expired?
        !!(expires_at && expires_at <= Time.now.to_i)
      end

      def refresh!
        @oauth2_client.refresh_token(refresh_token)
      end

      def to_hash
        params.merge(access_token: token, refresh_token: refresh_token, expires_at: expires_at)
      end
    end
  end
end
