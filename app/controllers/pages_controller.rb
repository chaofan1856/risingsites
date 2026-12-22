class PagesController < ApplicationController
  cache_page :about, :privacy, :terms, :contact, :faq, :advertise, :badges, :methodology
  # The hidden bot trap (BotGuard blocks outside visitors before they get here).
  def trap = head(:not_found)

  def about
    @month = DataMonth.current
    @facts = {
      sites: Site.ranked_count,
      categories: Site::CATEGORIES.size,
      months: DataMonth.issue_number,
      tlds: TldCheck::TLDS.size
    }
  end

  UPDATED_ON = Date.new(2026, 12, 22)

  def privacy
    @updated_on = UPDATED_ON
  end

  def terms
    @updated_on = UPDATED_ON
  end

  def contact
    @channels = ContactInfo.channels
  end

def faq
end

def advertise
  @slots = AdSlot::FORMATS.map { |k, fmt| { key: k, format: fmt, price: AdSlot.price_text(k), until: AdSlot.booked_until(k) } }
  @priced = @slots.any? { |s| s[:price] }
  @facts = { sites: Site.ranked_count, pages: 8, langs: I18n.available_locales.size, tracking: 0 }
end

def badges
  @q = SiteSearch.normalize(params[:d].to_s)
  if @q.present?
    search = SiteSearch.new(@q)
    @site = search.exact
    @suggestions = @site ? [] : search.suggestions(4)
  end
  @examples = Site.trending.limit(3).pluck(:domain)
  @badge_lang = params[:lang].presence_in(BadgesController::LANGS) || I18n.locale.to_s
  @badge_style = params[:style].presence_in(BadgesController::STYLES.keys) || "dark"
  @badge_show = params[:show].presence_in(BadgesController::SHOWS) || "rank"
end

  def methodology
    @anchors = TrafficEstimate::ANCHORS
  end
end
