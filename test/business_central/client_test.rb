# frozen_string_literal: true

require 'test_helper'
# rake test TEST=test/business_central/client_test.rb

class BusinessCentral::ClientTest < Minitest::Test
  def setup
    @client = BusinessCentral::Client.new
  end

  def test_authorize_client
    test_redirect_url = 'www.example.com'
    response = @client.authorize(oauth_authorize_callback: test_redirect_url)
    assert_match(%r{oauth2/authorize?}, response)
    assert_match(/redirect_uri=#{test_redirect_url}/, response)
  end

  def test_request_client_token
    test_redirect_url = 'www.example.com'
    test_access_token = '123'

    stub_request(:post, /#{BusinessCentral::Client::DEFAULT_LOGIN_URL}/)
      .to_return(
        status: 200,
        headers: {
          'Content-Type': 'application/json'
        },
        body: {
          access_token: test_access_token,
          refresh_token: '456',
          expires_in: 3600,
          token_type: 'Bearer'
        }.to_json
      )

    response = @client.request_token('code123', oauth_token_callback: test_redirect_url)
    assert_equal test_access_token, response.token
  end

  def test_authorize_client_from_token
    test_access_token = '123'
    @client.authorize_from_token(
      token: test_access_token,
      refresh_token: '456',
      expires_at: Time.now + 3600,
      expires_in: 3600
    )
    assert_equal test_access_token, @client.access_token.token
  end

  def test_refresh_token
    test_access_token = '789'

    @client.authorize_from_token(
      token: '123',
      refresh_token: '456',
      expires_at: Time.now + 3600,
      expires_in: 3600
    )

    stub_request(:post, /#{BusinessCentral::Client::DEFAULT_LOGIN_URL}/)
      .to_return(
        status: 200,
        headers: {
          'Content-Type': 'application/json'
        },
        body: {
          access_token: test_access_token,
          refresh_token: '101112',
          expires_in: 3600,
          token_type: 'Bearer'
        }.to_json
      )

    response = @client.refresh_token
    assert_equal test_access_token, response.token
    assert_equal '101112', response.refresh_token
    assert_same response, @client.access_token
  end

  def test_authorize_encodes_parameters_without_changing_input
    params = { state: 'a&b = c' }
    uri = URI(@client.authorize(params, oauth_authorize_callback: 'https://example.com/callback'))
    query = URI.decode_www_form(uri.query).to_h
    assert_equal 'a&b = c', query['state']
    assert_equal 'code', query['response_type']
    assert_equal 'https://api.businesscentral.dynamics.com', query['resource']
    assert_equal({ state: 'a&b = c' }, params)
  end

  def test_request_token_sends_credentials_and_code
    @client = BusinessCentral::Client.new(application_id: 'app', secret_key: 'secret')
    stub_request(:post, "#{BusinessCentral::Client::DEFAULT_LOGIN_URL}/oauth2/token?resource=https://api.businesscentral.dynamics.com")
      .with(body: { 'grant_type' => 'authorization_code', 'code' => 'a&b',
                    'redirect_uri' => 'https://example.com/callback',
                    'client_id' => 'app', 'client_secret' => 'secret' })
      .to_return(status: 200, body: { access_token: 'token', expires_in: 3600 }.to_json)
    token = @client.request_token('a&b', oauth_token_callback: 'https://example.com/callback')
    assert_equal 'token', token.token
    assert_in_delta Time.now.to_i + 3600, token.expires_at, 2
    refute token.expired?
  end

  def test_request_token_errors
    { 'invalid_client' => BusinessCentral::InvalidClientException,
      'invalid_grant' => BusinessCentral::InvalidGrantException,
      'unknown' => BusinessCentral::ApiException }.each do |error, exception|
      stub_request(:post, /login.microsoftonline.com/)
        .to_return(status: 400, body: { error: error, error_description: 'details' }.to_json)
      assert_raises(exception) { @client.request_token }
    end
  end

  def test_invalid_token_responses
    ['not json', '{}', 'null', '[]'].each do |body|
      stub_request(:post, /login.microsoftonline.com/).to_return(status: 200, body: body)
      assert_raises(BusinessCentral::ApiException) { @client.request_token }
    end
  end

  def test_refresh_preserves_refresh_token_when_not_rotated
    @client.authorize_from_token(token: 'old', refresh_token: 'refresh', expires_at: 1)
    assert @client.access_token.expired?
    stub_request(:post, /login.microsoftonline.com/)
      .with(body: hash_including('grant_type' => 'refresh_token', 'refresh_token' => 'refresh'))
      .to_return(status: 200, body: { access_token: 'new', expires_in: 3600 }.to_json)
    refreshed = @client.refresh_token
    assert_equal 'refresh', refreshed.refresh_token
    assert_same refreshed, @client.access_token
  end

  def test_refresh_token_throws_invalid_grant_exception
    @client.authorize_from_token(
      token: '123',
      refresh_token: '456',
      expires_at: Time.now + 3600,
      expires_in: 3600
    )
    stub_request(:post, /#{BusinessCentral::Client::DEFAULT_LOGIN_URL}/)
      .to_return(
        status: 422,
        headers: {
          'Content-Type': 'application/json'
        },
        body: {
          error: 'invalid_grant',
          error_description: 'Invalid grant was because it was invalid'
        }.to_json
      )

    assert_raises(BusinessCentral::InvalidGrantException) do
      @client.refresh_token
    end
  end

  def test_build_web_service_object
    @client.web_service.object('Company/Vendors')
    assert_equal @client.web_service.object_url, 'Company/Vendors'
  end
end
