class Admin::SitesController < Admin::BaseController
  FILTERS = {
    "visible" => "榜单上可见", "hidden" => "手动隐藏", "spam" => "赌博", "adult" => "成人",
    "other" => "可见但分类为“其他”", "claimed" => "站长已认证", "reviewed" => "已人工审核", "unlisted" => "未收录（打不开或跳转）"
  }.freeze
  PER_PAGE = 50

  def index
    @q = params[:q].to_s.strip.downcase
    @filter = params[:filter].presence_in(FILTERS.keys)
    scope = Site.all
    scope = scope.where("domain LIKE ? OR lower(name) LIKE ?", "%#{Site.sanitize_sql_like(@q)}%", "%#{Site.sanitize_sql_like(@q)}%") if @q.present?
    scope = case @filter
            when "visible" then scope.visible
            when "hidden" then scope.where(hidden: true)
            when "spam" then scope.where(spam: true)
            when "adult" then scope.where(adult: true)
            when "other" then scope.visible.where(category: "other")
            when "claimed" then scope.where.not(claimed_at: nil)
            when "reviewed" then scope.where.not(reviewed_at: nil)
            when "unlisted" then scope.where(listed: false)
            else scope
            end
    scope = scope.where.not(latest_rank: nil) if @q.blank? && @filter.nil?
    @page = [params[:page].to_i, 1].max
    @sites = scope.order(Arel.sql("latest_rank ASC NULLS LAST")).offset((@page - 1) * PER_PAGE).limit(PER_PAGE + 1).to_a
    @more = @sites.size > PER_PAGE
    @sites = @sites.first(PER_PAGE)
  end

  def edit
    @site = Site.find(params[:id])
    @countries = I18n.t("countries").map { |code, name| ["#{name} (#{code})", code.to_s] }.sort_by(&:first)
  end

  def update
    site = Site.find(params[:id])
    attrs = params.require(:site).permit(:name, :description, :category, :country, :hidden, :spam, :adult, :listed)
    attrs[:name] = attrs[:name].to_s.squish.presence
    attrs[:description] = attrs[:description].to_s.squish.presence
    attrs[:category] = attrs[:category].presence_in(Site::CATEGORIES) || site.category
    attrs[:country] = attrs[:country].presence
    site.update!(attrs.merge(reviewed_at: Time.current))
    Rails.cache.clear # boards and reports are cached; show the change now
    redirect_to edit_admin_site_path(site, saved: 1), status: :see_other
  end

  # Quick hide / show from the list.
  def toggle_hidden
    site = Site.find(params[:id])
    site.update!(hidden: !site.hidden, reviewed_at: Time.current)
    Rails.cache.clear
    redirect_back fallback_location: admin_sites_path, status: :see_other
  end
end
