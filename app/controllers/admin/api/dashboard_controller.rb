module Admin
  module Api
    class DashboardController < BaseController
      def show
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
        claims = SiteClaim.where.not(verified_at: nil)
        month = DataMonth.current
        render json: {
          data_month: month.strftime("%Y-%m"),
          months: MonthlyRank.distinct.count(:month),
          sites: sites.transform_values(&:to_i),
          categories: Site.visible.group(:category).count,
          review: Site.needs_review.count,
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

      # After editing data outside the console (scripts, imports): show it on the site at once.
      def clear_cache
        clear_public_cache
        DataMonth.reset!
        render json: { cleared: true }
      end
    end
  end
end
