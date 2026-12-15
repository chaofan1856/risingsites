# The signed-in visitor's own page: who they are, what an account unlocks, sign out, delete.
class AccountsController < ApplicationController
  before_action { require_login! }

  def show
    response.headers["Cache-Control"] = PageCache::PRIVATE
    @welcome = params[:welcome].present?
  end

  def sign_out_everywhere
    current_user.sign_out_everywhere!
    sign_out!
    redirect_to root_path, status: :see_other
  end

  def destroy
    current_user.destroy!
    sign_out!
    redirect_to root_path(account_deleted: 1), status: :see_other
  end
end
