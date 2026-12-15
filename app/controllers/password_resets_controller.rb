# Forgotten password: an email with a link (30 minutes, works once) to choose a new one.
# The "sent" page reads the same whether or not the address has an account.
class PasswordResetsController < ApplicationController
  include LoginThrottle

  def new
  end

  def create
    email = params[:email].to_s.strip.downcase.first(254)
    return redirect_to(password_reset_sent_path, status: :see_other) if params[:website].present?
    if throttled?("reset", 10)
      @error = :busy
      return render(:new, status: :too_many_requests)
    end
    User.find_by(email: email)&.send_password_reset(I18n.locale.to_s)
    redirect_to password_reset_sent_path, status: :see_other
  end

  def sent
  end

  def edit
    @user = User.find_by_password_reset_token(params[:token])
  end

  def update
    @user = User.find_by_password_reset_token(params[:token])
    return render(:edit, status: :unprocessable_content) unless @user
    @user.password = params[:password].to_s
    unless @user.password.present? && @user.save
      @error = :short
      return render(:edit, status: :unprocessable_content)
    end
    @user.sign_out_everywhere!
    sign_in!(@user)
    redirect_to account_path(reset: 1), status: :see_other
  end
end
