# The signed-in visitor's own page: who they are, what an account unlocks, password, sign out, delete.
class AccountsController < ApplicationController
  before_action { require_login! }

  def show
    response.headers["Cache-Control"] = PageCache::PRIVATE
    @welcome = params[:welcome].present?
    @notice = :reset_done if params[:reset].present?
    @notice = :password_saved if params[:password].present?
  end

  # Change the password (or set one, for an account made with Google). Other devices sign out.
  def password
    user = current_user
    response.headers["Cache-Control"] = PageCache::PRIVATE
    if user.password? && !user.authenticate(params[:current_password].to_s)
      @password_error = :wrong
    else
      user.password = params[:password].to_s
      @password_error = :short unless user.password.present? && user.save
    end
    return render(:show, status: :unprocessable_content) if @password_error
    user.sign_out_everywhere!
    sign_in!(user)
    redirect_to account_path(password: 1, anchor: "password"), status: :see_other
  end

  def sign_out_everywhere
    current_user.sign_out_everywhere!
    sign_out!
    redirect_to root_path, status: :see_other
  end

  def destroy
    current_user.close!
    sign_out!
    redirect_to root_path(account_deleted: 1), status: :see_other
  rescue StripeClient::Error => e
    Rails.error.report(e, handled: false)
    @notice = :delete_failed
    response.headers["Cache-Control"] = PageCache::PRIVATE
    render :show, status: :service_unavailable
  end
end
