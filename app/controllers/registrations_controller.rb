# Sign-up with an email and a password of the visitor's own (or Google, from the same page).
class RegistrationsController < ApplicationController
  include LoginThrottle

  def new
    return redirect_to(safe_return_to(params[:return_to]) || account_path, status: :see_other) if signed_in?
    @return_to = safe_return_to(params[:return_to])
    @google = GoogleAuth.ready?
  end

  def create
    @return_to = safe_return_to(params[:return_to])
    @google = GoogleAuth.ready?
    @email = params[:email].to_s.strip.first(254)
    return head(:ok) if params[:website].present? # bots fill in every field
    return render_error(:busy, :too_many_requests) if throttled?("signup", 10)
    user = User.new(email: @email, password: params[:password].to_s, locale: I18n.locale.to_s)
    unless user.save(context: %i[create signup])
      return render_error(registration_error(user), :unprocessable_content)
    end
    sign_in!(user)
    redirect_to @return_to || account_path(welcome: 1), status: :see_other
  end

  private

  def registration_error(user)
    return :taken if user.errors.of_kind?(:email, :taken)
    return :email if user.errors.include?(:email)
    :short
  end

  def render_error(error, status)
    @error = error
    render :new, status: status
  end
end
