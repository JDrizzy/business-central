ENV['RAILS_ENV'] = 'test'
ENV['BC_TENANT_ID'] = 'test-tenant'
ENV['BC_APPLICATION_ID'] = 'test-app'
ENV['BC_SECRET_KEY'] = 'test-secret'
ENV['BC_COMPANY_ID'] = 'test-company'
ENV['BC_API_URL'] = 'https://api.businesscentral.dynamics.com/v2.0/test-tenant/production/api/v2.0'
ENV['BC_REDIRECT_URI'] = 'http://localhost:3000/oauth/callback'

require_relative '../config/environment'
require 'rails/test_help'
require 'webmock/minitest'

WebMock.disable_net_connect!

class DemoTest < ActionDispatch::IntegrationTest
  TOKEN_URL = 'https://login.microsoftonline.com/test-tenant/oauth2/token'
  RESOURCE = 'https://api.businesscentral.dynamics.com'
  VENDORS_URL = "#{ENV.fetch('BC_API_URL')}/companies(test-company)/vendors"

  test 'home offers Microsoft sign-in' do
    get '/'
    assert_response :success
    assert_select 'form[action="/login"] button', 'Sign in with Microsoft'
  end

  test 'vendors require authentication' do
    get '/vendors'
    assert_redirected_to '/'
  end

  test 'login uses tenant-specific OAuth URL and configured callback' do
    query = start_login
    assert_equal 'test-app', query['client_id']
    assert_equal ENV.fetch('BC_REDIRECT_URI'), query['redirect_uri']
    assert_equal RESOURCE, query['resource']
    assert_equal 'code', query['response_type']
    assert_equal 64, query['state'].length
  end

  test 'callback rejects invalid or absent state without exchanging a code' do
    start_login
    get '/oauth/callback', params: { code: 'code', state: 'incorrect' }
    assert_response :bad_request
    get '/oauth/callback', params: { code: 'code' }
    assert_response :bad_request
    assert_not_requested :post, /login.microsoftonline.com/
  end

  test 'callback handles denied consent and missing code' do
    state = start_login.fetch('state')
    get '/oauth/callback', params: { state: state, error: 'access_denied' }
    assert_response :bad_request
    state = start_login.fetch('state')
    get '/oauth/callback', params: { state: state }
    assert_response :bad_request
  end

  test 'authentication fetches vendors and logout removes access' do
    authenticate
    request = stub_request(:get, VENDORS_URL)
      .with(headers: { 'Authorization' => 'Bearer access-token' })
      .to_return(status: 200, body: { value: [{ displayName: 'Example Vendor' }] }.to_json)

    follow_redirect!
    assert_response :success
    assert_includes response.body, 'Example Vendor'
    assert_requested request

    delete '/logout'
    assert_redirected_to '/'
    get '/vendors'
    assert_redirected_to '/'
  end

  test 'expired access tokens are refreshed before fetching vendors' do
    authenticate(expires_in: -1)
    refresh = stub_request(:post, TOKEN_URL).with(query: { resource: RESOURCE }, body: {
      grant_type: 'refresh_token', refresh_token: 'refresh-token',
      client_id: 'test-app', client_secret: 'test-secret'
    }).to_return(status: 200, body: {
      access_token: 'new-access', refresh_token: 'new-refresh', expires_in: 3600
    }.to_json)
    stub_request(:get, VENDORS_URL)
      .with(headers: { 'Authorization' => 'Bearer new-access' })
      .to_return(status: 200, body: { value: [] }.to_json)

    follow_redirect!
    assert_response :success
    assert_includes response.body, 'No vendors were returned'
    assert_requested refresh
    get '/vendors'
    assert_response :success
    assert_requested refresh, times: 1
  end

  test 'revoked grants return the user to sign-in' do
    authenticate(expires_in: -1)
    stub_request(:post, TOKEN_URL).with(query: { resource: RESOURCE })
      .to_return(status: 400, body: { error: 'invalid_grant' }.to_json)

    follow_redirect!
    assert_redirected_to '/'
    get '/vendors'
    assert_redirected_to '/'
  end

  test 'API failures show a useful error without exposing tokens' do
    authenticate
    stub_request(:get, VENDORS_URL)
      .to_return(status: 500, body: { error: { message: 'secret details' } }.to_json)

    follow_redirect!
    assert_response :bad_gateway
    assert_includes response.body, 'Business Central could not complete the request'
    refute_includes response.body, 'secret details'
  end

  private

  def start_login
    post '/login'
    assert_response :redirect
    uri = URI(response.location)
    assert_equal 'login.microsoftonline.com', uri.host
    assert_equal '/test-tenant/oauth2/authorize', uri.path
    URI.decode_www_form(uri.query).to_h
  end

  def authenticate(expires_in: 3600)
    state = start_login.fetch('state')
    stub_request(:post, TOKEN_URL).with(query: { resource: RESOURCE }, body: {
      grant_type: 'authorization_code', code: 'test-code',
      redirect_uri: ENV.fetch('BC_REDIRECT_URI'),
      client_id: 'test-app', client_secret: 'test-secret'
    }).to_return(status: 200, body: {
      access_token: 'access-token', refresh_token: 'refresh-token', expires_in: expires_in
    }.to_json)

    get '/oauth/callback', params: { code: 'test-code', state: state }
    assert_redirected_to '/vendors'
  end
end
