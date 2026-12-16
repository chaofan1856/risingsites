# Reads a site's homepage again when someone opens a page whose details are old
# (SiteLookup::STALE_AFTER). Runs after the page is sent, so the visitor never waits.
class SiteRefreshJob < ApplicationJob
  def perform(site_id)
    site = Site.find_by(id: site_id) or return
    return if site.crawled_at && site.crawled_at > SiteLookup::STALE_AFTER.ago
    SiteLookup.refresh(site)
  end
end
