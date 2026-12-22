module Admin
  module Api
    class DashboardController < BaseController
      def show
        figures = site_figures
        claims = SiteClaim.where.not(verified_at: nil)
        month = DataMonth.current
        render json: {
          data_month: month.strftime("%Y-%m"),
          **figures,
          new_lookups_7d: Site.where(latest_rank: nil).where("created_at > ?", 7.days.ago).count,
          claims: { verified: claims.count, feedback_open: claims.where.not(feedback: [ nil, "" ]).where(feedback_done_at: nil).count },
          subscribers: { active: Subscriber.active.count, pending: Subscriber.where(confirmed_at: nil, unsubscribed_at: nil).count,
                         sent_this_month: Subscriber.active.where(last_sent_month: month).count },
          ads: { live: Ad.live.count, slots: AdSlot::FORMATS.size },
          mail: { ready: Setting.mail_ready?, sent_30d: EmailMessage.where(status: %w[sent logged]).where("created_at > ?", 30.days.ago).count,
                  failed_30d: EmailMessage.where(status: "failed").where("created_at > ?", 30.days.ago).count },
          seo: { indexing: Setting.get("seo.indexing") },
          analytics: { tag: Setting.get("analytics.gtm_id").presence || Setting.get("analytics.ga_measurement_id").presence, report: GoogleAnalytics.configured? }
        }
      end

      # After editing data outside the console (scripts, imports): new pages at once, new figures in a minute or two.
      def clear_cache
        DataMonth.reset!
        RankIndex.reset!
        StatsCache.changed!
        render json: { cleared: true }
      end

      private

      # Counts over the whole site table, seconds of work: kept a few minutes, and dropped when
      # an edit changes them (StatsCache.changed!).
      def site_figures
        Rails.cache.fetch(StatsCache::DASHBOARD_KEY, expires_in: 5.minutes) do
          sites = Site.connection.select_one(<<~SQL)
            SELECT count(*) AS total,
                   count(*) FILTER (WHERE latest_rank IS NOT NULL) AS ranked,
                   count(*) FILTER (WHERE #{Site::VISIBLE_SQL}) AS visible,
                   count(*) FILTER (WHERE hidden) AS hidden,
                   count(*) FILTER (WHERE adult) AS adult,
                   count(*) FILTER (WHERE spam) AS spam,
                   count(*) FILTER (WHERE claimed_at IS NOT NULL) AS claimed,
                   count(*) FILTER (WHERE reviewed_at IS NOT NULL) AS reviewed,
                   count(*) FILTER (WHERE latest_rank IS NULL) AS looked_up,
                   count(*) FILTER (WHERE crawled_at IS NOT NULL) AS crawled
            FROM sites
          SQL
          { months: MonthlyReport.months.size, sites: sites.transform_values(&:to_i),
            categories: Site.category_counts, review: Site.needs_review.count }
        end
      end
    end
  end
end
