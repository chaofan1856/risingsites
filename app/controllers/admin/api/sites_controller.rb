module Admin
  module Api
    # Hand maintenance of the site data. A hand edit marks the site as checked (reviewed_at), so
    # later crawls and reclassify runs keep what was set here.
    class SitesController < BaseController
      FILTERS = {
        "visible" => -> { Site.visible }, "hidden" => -> { Site.where(hidden: true) },
        "adult" => -> { Site.where(adult: true) }, "spam" => -> { Site.where(spam: true) },
        "unlisted" => -> { Site.where(listed: false) }, "lookup" => -> { Site.where(latest_rank: nil) },
        "claimed" => -> { Site.where.not(claimed_at: nil) }, "reviewed" => -> { Site.where.not(reviewed_at: nil) },
        "noname" => -> { Site.where(name: nil).where.not(latest_rank: nil) },
        "review" => -> { Site.needs_review }
      }.freeze
      # Narrower views of the review list: why a site is waiting.
      REVIEW_WHY = {
        "junk_name" => ->(s) { s.where("translate(sites.name, #{Site::BLANKS}, '') = '' OR btrim(sites.name) ~* '^(#{Site::JUNK_NAME})$'") },
        "no_desc" => ->(s) { s.where("translate(coalesce(sites.description, ''), #{Site::BLANKS}, '') = ''") },
        # Several waiting sites with the same name: usually one operator's batch of domains.
        "same_name" => ->(s) { s.where(name: Site.needs_review.group(:name).having("count(*) > 1").select(:name)) }
      }.freeze
      BATCH = { "approve" => { board_approved: true }, "hide" => { hidden: true } }.freeze
      SORTS = { "rank" => "latest_rank ASC NULLS LAST", "growth" => "growth_3m DESC NULLS LAST",
                "new" => "created_at DESC", "updated" => "updated_at DESC" }.freeze
      EDITABLE = %i[name description category country hidden adult spam listed board_approved].freeze

      def index
        scope = FILTERS.fetch(params[:filter].to_s, -> { Site.all }).call
        scope = scope.where(category: params[:category]) if params[:category].in?(Site::CATEGORIES)
        scope = REVIEW_WHY[params[:why]].call(scope) if params[:filter] == "review" && REVIEW_WHY.key?(params[:why])
        if (q = params[:q].to_s.strip.downcase).present?
          like = "%#{Site.sanitize_sql_like(q)}%"
          scope = scope.where("sites.domain LIKE :q OR lower(sites.name) LIKE :q", q: like)
        end
        order = SORTS.fetch(params[:sort].to_s, SORTS["rank"])
        order = "sites.name, #{order}" if params[:why] == "same_name" # keep each batch together
        scope = scope.order(Arel.sql(order), :id)
        rows, page = paginate(scope)
        render json: { items: rows.map { |s| row(s) }, **page }
      end

      def show
        site = Site.find(params[:id])
        render json: row(site).merge(
          description: site.description, html_lang: site.html_lang, registered_on: site.registered_on, first_seen_on: site.first_seen_on,
          payment_providers: site.payment_providers, crawled_at: site.crawled_at, created_at: site.created_at,
          history: site.monthly_ranks.last(12).map { |m| { month: m.month.strftime("%Y-%m"), rank: m.rank, visits: m.visits } },
          claims: site.site_claims.where.not(verified_at: nil).order(:verified_at).map { |c| { id: c.id, verified_by: c.verified_by, verified_at: c.verified_at } }
        )
      end

      # Add a site by domain (also ones not in the ranking): fetched now like a live lookup.
      def create
        domain = params[:domain].to_s.strip.downcase.sub(%r{\Ahttps?://}, "").sub(%r{[/?#].*\z}, "").delete_prefix("www.")
        return render(json: { error: "域名格式不对，例如 example.com" }, status: :unprocessable_content) unless SiteLookup.valid?(domain)
        site = Site.find_by(domain: domain)
        return render(json: row(site).merge(existed: true)) if site
        return render(json: { error: "这个域名现在打不开（没有 DNS 解析）" }, status: :unprocessable_content) unless SiteLookup.resolves?(domain)
        site = Site.create!(domain: domain, tld: domain.split(".").last, category: "other", listed: false)
        render json: row(SiteLookup.refresh(site)), status: :created
      end

      def update
        site = Site.find(params[:id])
        attrs = params.fetch(:site, {}).permit(*EDITABLE)
        attrs[:category] = nil if attrs.key?(:category) && !attrs[:category].in?(Site::CATEGORIES)
        attrs[:country] = attrs[:country].to_s.strip.upcase.presence if attrs.key?(:country)
        attrs[:name] = attrs[:name].to_s.strip.presence if attrs.key?(:name)
        attrs[:description] = attrs[:description].to_s.strip.presence if attrs.key?(:description)
        return render(json: { error: "国家代码是两个字母，例如 CN、US" }, status: :unprocessable_content) if attrs[:country] && attrs[:country] !~ /\A[A-Z]{2}\z/
        before = standing(site)
        site.assign_attributes(attrs)
        site.reviewed_at = params[:locked] == false ? nil : Time.current
        refresh_site(before, site) { site.save!(validate: false) }
        render json: row(site)
      end

      # The review list's bulk buttons: approve for the boards, or hide, up to 500 at once.
      def batch
        attrs = BATCH[params[:do].to_s] or return render(json: { error: "未知操作" }, status: :unprocessable_content)
        ids = Array(params[:ids]).map(&:to_i).uniq.first(500)
        return render(json: { error: "请先勾选网站" }, status: :unprocessable_content) if ids.empty?
        n = Site.where(id: ids).update_all(attrs.merge(reviewed_at: Time.current, updated_at: Time.current))
        StatsCache.changed!
        render json: { updated: n }
      end

      # Fetch the homepage again (name, description, payments…). Checked fields are kept.
      def recrawl
        site = Site.find(params[:id])
        result = Timeout.timeout(15) { HomepageCrawl.new(site.domain).call } rescue nil
        return render(json: { error: "首页没有打开（超时或拒绝访问）" }, status: :unprocessable_content) unless result
        refresh_site(standing(site), site) { site.apply_crawl!(result); site.reload }
        render json: row(site)
      end

      private

      # What the counts and boards depend on. A new name or description alone only needs new pages.
      def standing(s) = [ visible?(s), s.board_ready?, s.category, s.country, s.payment_providers ]

      def refresh_site(before, site)
        yield
        standing(site) == before ? StatsCache.drop_pages : StatsCache.changed!
      end

      def row(s)
        { id: s.id, domain: s.domain, name: s.name, category: s.category, country: s.country, latest_rank: s.latest_rank,
          latest_visits: s.latest_visits, growth_3m: s.growth_3m, hidden: s.hidden, adult: s.adult, spam: s.spam, listed: s.listed,
          claimed_at: s.claimed_at, reviewed_at: s.reviewed_at, updated_at: s.updated_at, visible: visible?(s),
          board_approved: s.board_approved, board_ready: s.board_ready? }
      end

      def visible?(s) = !s.adult && !s.spam && !s.hidden && s.listed && s.name.present? && s.latest_rank.present?
    end
  end
end
