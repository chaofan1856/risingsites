# Who is signed in, from the rs_user cookie (a signed token, see User). Visitors without the
# cookie cost nothing extra and keep getting the cached pages; signed-in people get pages
# made for them, never stored or shared by a CDN.
module UserLogin
  extend ActiveSupport::Concern

  included do
    helper_method :current_user, :signed_in?
  end

  private

  def current_user
    return @current_user if defined?(@current_user)
    token = cookies[User::COOKIE]
    @current_user = token.present? ? User.find_by_token_for(:cookie, token) : nil
  end

  def signed_in? = current_user.present?

  def sign_in!(user)
    user.signed_in!
    cookies[User::COOKIE] = { value: user.generate_token_for(:cookie), expires: 1.year, httponly: true,
                              same_site: :lax, secure: Rails.env.production? }
    @current_user = user
  end

  def sign_out!
    cookies.delete(User::COOKIE)
    @current_user = nil
  end

  # Where to go after signing in: a path on this site only.
  def safe_return_to(path)
    path = path.to_s
    path.start_with?("/") && !path.start_with?("//") && !path.include?("\\") && path.size < 500 ? path : nil
  end

  # For pages that need an account (CSV downloads): off to the login page, then back.
  def require_login!
    return true if signed_in?
    redirect_to login_path(return_to: request.fullpath), status: :see_other
    false
  end
end
