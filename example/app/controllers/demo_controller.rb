class DemoController < ActionController::Base
  protect_from_forgery with: :exception

  rescue_from BusinessCentral::BusinessCentralError do
    render plain: 'Business Central could not complete the request. Check your app configuration and permissions.',
           status: :bad_gateway
  end

  rescue_from BusinessCentral::InvalidGrantException, BusinessCentral::UnauthorizedException do
    reset_session
    redirect_to root_path, alert: 'Your authorization expired. Please sign in again.'
  end

  def index; end

  def login
    session[:oauth_state] = SecureRandom.hex(32)
    redirect_to client.authorize({ state: session[:oauth_state] },
                                 oauth_authorize_callback: redirect_uri), allow_other_host: true
  end

  def callback
    expected_state = session[:oauth_state]
    unless expected_state.present? && params[:state].is_a?(String) &&
           ActiveSupport::SecurityUtils.secure_compare(expected_state, params[:state])
      return render plain: 'Invalid OAuth state. Start sign-in again.', status: :bad_request
    end
    if params[:error].present? || params[:code].blank?
      return render plain: 'Authorization was not completed. Start sign-in again.',
                    status: :bad_request
    end

    token = client.request_token(params[:code], oauth_token_callback: redirect_uri)
    reset_session
    store_token(token)
    redirect_to vendors_path
  end

  def vendors
    return redirect_to root_path, alert: 'Sign in to view vendors.' unless session[:bc_token]

    token = client.authorize_from_token(**session[:bc_token].symbolize_keys)
    store_token(client.refresh_token) if token.expired?
    @vendors = client.vendors.all
  end

  def logout
    reset_session
    redirect_to root_path
  end

  private

  def client
    @client ||= BusinessCentral::Client.new(
      application_id: ENV.fetch('BC_APPLICATION_ID'),
      secret_key: ENV.fetch('BC_SECRET_KEY'),
      oauth2_login_url: "https://login.microsoftonline.com/#{ENV.fetch('BC_TENANT_ID')}",
      url: ENV.fetch('BC_API_URL'),
      default_company_id: ENV.fetch('BC_COMPANY_ID'),
      debug: ENV.fetch('BC_DEBUG', false)
    )
  end

  def redirect_uri
    ENV.fetch('BC_REDIRECT_URI', 'http://localhost:3000/oauth/callback')
  end

  def store_token(token)
    session[:bc_token] = {
      token: token.token,
      refresh_token: token.refresh_token,
      expires_at: token.expires_at
    }
  end
end
