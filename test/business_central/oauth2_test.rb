# frozen_string_literal: true

require 'test_helper'

class BusinessCentral::OAuth2Test < Minitest::Test
  LOGIN_URL = 'https://login.microsoftonline.com/test-tenant'
  RESOURCE = 'https://api.businesscentral.dynamics.com'
  CALLBACK = 'https://example.com/callback?return_to=/orders&mode=edit'

  def setup
    @oauth2 = BusinessCentral::OAuth2.new(
      application_id: 'app-id', secret_key: 'secret&with=special+characters',
      login_url: "#{LOGIN_URL}/"
    )
    @token_url = "#{LOGIN_URL}/oauth2/token?#{URI.encode_www_form(resource: RESOURCE)}"
  end

  def test_authorize_uses_tenant_url_and_encodes_parameters
    params = { state: 'state&with=special+characters', scope: 'read write' }
    original = params.dup
    uri = URI(@oauth2.authorize(params, oauth_authorize_callback: CALLBACK))

    assert_equal "#{LOGIN_URL}/oauth2/authorize", "#{uri.scheme}://#{uri.host}#{uri.path}"
    assert_equal({ 'resource' => RESOURCE, 'client_id' => 'app-id', 'response_type' => 'code',
                   'redirect_uri' => CALLBACK, 'state' => params[:state], 'scope' => 'read write' },
                 URI.decode_www_form(uri.query).to_h)
    assert_equal original, params
  end

  def test_request_token_posts_form_and_returns_access_token
    request = stub_token_response(access_token: 'access', refresh_token: 'refresh',
                                  expires_in: 3600, token_type: 'Bearer')
              .with(body: credentials.merge('grant_type' => 'authorization_code',
                                            'code' => 'code&=+', 'redirect_uri' => CALLBACK),
                    headers: { 'Accept' => 'application/json',
                               'Content-Type' => 'application/x-www-form-urlencoded' })

    token = @oauth2.request_token('code&=+', oauth_token_callback: CALLBACK)

    assert_requested request
    assert_instance_of BusinessCentral::OAuth2::AccessToken, token
    assert_equal 'access', token.token
    assert_equal 'refresh', token.refresh_token
  end

  def test_request_token_preserves_metadata_and_calculates_expiration
    stub_token_response(access_token: 'access', expires_in: 3600, token_type: 'Bearer')

    token = @oauth2.request_token

    assert_equal 'Bearer', token.params['token_type']
    assert_in_delta Time.now.to_i + 3600, token.expires_at, 2
    refute token.expired?
  end

  def test_authorize_from_token_preserves_explicit_expiration
    token = @oauth2.authorize_from_token(
      token: 'stored', refresh_token: 'refresh', expires_at: 1, expires_in: 3600
    )

    assert_equal 'stored', token.token
    assert_equal 'refresh', token.refresh_token
    assert_equal 1, token.expires_at
    assert token.expired?
  end

  def test_authorize_from_token_calculates_expiration_from_duration
    token = @oauth2.authorize_from_token(token: 'stored', expires_in: 3600)

    assert_in_delta Time.now.to_i + 3600, token.expires_at, 2
    refute token.expired?
  end

  def test_authorize_from_token_without_expiration
    token = @oauth2.authorize_from_token(token: 'stored')

    assert_nil token.expires_at
    refute token.expired?
  end

  def test_refresh_token_posts_refresh_grant_and_rotates_token
    request = stub_token_response(access_token: 'new-access', refresh_token: 'new-refresh')
              .with(body: credentials.merge('grant_type' => 'refresh_token',
                                            'refresh_token' => 'old-refresh'))

    token = @oauth2.refresh_token('old-refresh')

    assert_requested request
    assert_equal 'new-access', token.token
    assert_equal 'new-refresh', token.refresh_token
  end

  def test_access_token_can_refresh_without_rotation
    token = @oauth2.authorize_from_token(token: 'old-access', refresh_token: 'old-refresh')
    stub_token_response(access_token: 'new-access', expires_in: 3600)
      .with(body: credentials.merge('grant_type' => 'refresh_token',
                                    'refresh_token' => 'old-refresh'))

    refreshed = token.refresh!

    assert_equal 'new-access', refreshed.token
    assert_equal 'old-refresh', refreshed.refresh_token
    assert_equal 'old-access', token.token
  end

  def test_invalid_client_error
    stub_token_response(
      { error: 'invalid_client', error_description: 'Bad credentials' }, status: 401
    )

    assert_raises(BusinessCentral::InvalidClientException) { @oauth2.request_token }
  end

  def test_invalid_grant_error_preserves_description
    stub_token_response({ error: 'invalid_grant', error_description: 'Grant expired' }, status: 400)

    error = assert_raises(BusinessCentral::InvalidGrantException) { @oauth2.refresh_token('old') }
    assert_equal 'Grant expired', error.error_message
  end

  def test_unknown_error_uses_description
    stub_token_response({ error: 'unknown', error_description: 'Service unavailable' }, status: 503)

    error = assert_raises(BusinessCentral::ApiException) { @oauth2.request_token }
    assert_equal 'Service unavailable', error.message
  end

  def test_http_error_without_description_uses_response_body
    body = { error: 'unknown' }
    stub_token_response(body, status: 500)

    error = assert_raises(BusinessCentral::ApiException) { @oauth2.request_token }
    assert_equal body.to_json, error.message
  end

  def test_error_in_successful_http_response_is_rejected
    stub_token_response(error: 'invalid_client')

    assert_raises(BusinessCentral::InvalidClientException) { @oauth2.request_token }
  end

  def test_malformed_json_is_rejected
    stub_request(:post, @token_url).to_return(status: 200, body: 'not json')

    error = assert_raises(BusinessCentral::ApiException) { @oauth2.request_token }
    assert_equal 'Invalid JSON in token response', error.message
  end

  def test_non_object_json_is_rejected
    [nil, [], 'string', 123].each do |body|
      stub_token_response(body)

      error = assert_raises(BusinessCentral::ApiException) { @oauth2.request_token }
      assert_equal 'Invalid token response', error.message
    end
  end

  def test_missing_empty_or_non_string_access_token_is_rejected
    [{}, { access_token: '' }, { access_token: nil }, { access_token: 123 }].each do |body|
      stub_token_response(body)

      error = assert_raises(BusinessCentral::ApiException) { @oauth2.request_token }
      assert_equal 'Token response is missing an access token', error.message
    end
  end

  private

  def credentials
    { 'client_id' => 'app-id', 'client_secret' => 'secret&with=special+characters' }
  end

  def stub_token_response(body = {}, status: 200, **attributes)
    body = attributes unless attributes.empty?
    stub_request(:post, @token_url)
      .to_return(status: status, body: body.to_json,
                 headers: { 'Content-Type' => 'application/json' })
  end
end
