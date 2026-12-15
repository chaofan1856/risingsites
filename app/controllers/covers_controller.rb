# Article cover images made in the console (storage/covers), served with a long cache:
# every new cover gets a new file name.
class CoversController < ApplicationController
  def show
    name = params[:file].to_s[/\A[a-z0-9-]+\z/]
    path = name && ArticleCover.dir.join("#{name}.jpg")
    raise ActionController::RoutingError, "no cover" unless path&.file?
    expires_in 1.year, public: true
    send_file path, type: "image/jpeg", disposition: "inline"
  end
end
