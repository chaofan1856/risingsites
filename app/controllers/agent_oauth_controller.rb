# Sign-in for assistants that connect to /mcp: OAuth 2.1 with PKCE, public clients only. The
# owner agrees in the console (/admin/oauth/authorize, Admin::Api::AgentController#allow).
class AgentOauthController < ActionController::API
  before_action { response.headers["Cache-Control"] = "no-store" }
  rate_limit to: 30, within: 1.hour, only: :register, name: "register", with: -> { oauth_error("temporarily_unavailable", :too_many_requests) }
  rate_limit to: 60, within: 10.minutes, only: :token, name: "token", with: -> { oauth_error("temporarily_unavailable", :too_many_requests) }

  def resource
    render json: { resource: mcp_url, authorization_servers: [ request.base_url ], bearer_methods_supported: [ "header" ], resource_name: "RisingSites" }
  end

  def server
    render json: {
      issuer: request.base_url, authorization_endpoint: admin_agent_authorize_url, token_endpoint: agent_token_url, registration_endpoint: agent_register_url,
      response_types_supported: [ "code" ], grant_types_supported: %w[authorization_code refresh_token], code_challenge_methods_supported: [ "S256" ],
      token_endpoint_auth_methods_supported: [ "none" ], authorization_response_iss_parameter_supported: true
    }
  end

  def register
    client = AgentClient.register(params[:client_name], params[:redirect_uris]) or return oauth_error("invalid_redirect_uri")
    render json: { client_id: client.id, client_name: client.name, redirect_uris: client.redirect_uris, token_endpoint_auth_method: "none",
                   grant_types: %w[authorization_code refresh_token], response_types: [ "code" ], client_id_issued_at: Time.current.to_i }, status: :created
  end

  def token
    key = case params[:grant_type]
    when "authorization_code"
      AgentKey.redeem(code: params[:code].to_s, client_id: params[:client_id], redirect_uri: params[:redirect_uri].to_s, code_verifier: params[:code_verifier])
    when "refresh_token"
      AgentKey.renew(token: params[:refresh_token], client_id: params[:client_id])
    else return oauth_error("unsupported_grant_type")
    end
    return oauth_error("invalid_grant") unless key
    render json: { access_token: key.access_token, token_type: "Bearer", expires_in: AgentKey::ACCESS_TTL.to_i, refresh_token: key.refresh_token }
  end

  private

  def oauth_error(code, status = :bad_request) = render(json: { error: code }, status: status)
end
