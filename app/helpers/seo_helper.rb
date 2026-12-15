# <head> tags driven by 后台 → 系统设置 → SEO: titles, descriptions, robots, share cards,
# webmaster verification, and per-page overrides (SeoPage).
module SeoHelper
  VERIFICATIONS = { "google" => "google-site-verification", "bing" => "msvalidate.01", "baidu" => "baidu-site-verification",
                    "naver" => "naver-site-verification", "yandex" => "yandex-verification" }.freeze

  def seo_page
    return @seo_page if defined?(@seo_page)
    @seo_page = SeoPage.for(request.path)
  end

  def seo_title
    return seo_page.title if seo_page&.title.present?
    home = Setting.localized("seo.titles") if controller_name == "home" && action_name == "index"
    home || [ content_for(:title), t("brand_full") ].compact.join(" · ")
  end

  def seo_description
    seo_page&.description.presence || content_for(:description).presence || Setting.localized("seo.descriptions") || t("tagline")
  end

  def seo_indexable? = Setting.get("seo.indexing") && !seo_page&.noindex && !content_for?(:noindex)

  def seo_image
    content_for(:og_image).presence || Setting.get("seo.og_image").presence
  end

  def seo_meta_tags
    tags = []
    tags << tag.meta(name: "robots", content: "noindex") unless seo_indexable?
    tags << tag.meta(property: "og:site_name", content: t("brand_full"))
    tags << tag.meta(property: "og:type", content: "website")
    tags << tag.meta(property: "og:title", content: seo_title)
    tags << tag.meta(property: "og:description", content: seo_description)
    tags << tag.meta(property: "og:url", content: request.base_url + request.path)
    tags << tag.meta(property: "og:locale", content: html_lang.tr("-", "_"))
    if (image = seo_image)
      tags << tag.meta(property: "og:image", content: image)
      tags << tag.meta(name: "twitter:card", content: "summary_large_image")
    else
      tags << tag.meta(name: "twitter:card", content: "summary")
    end
    VERIFICATIONS.each do |key, name|
      code = Setting.get("seo.#{key}_verification").to_s.strip
      tags << tag.meta(name: name, content: code) if code.present?
    end
    safe_join(tags, "\n    ")
  end

  # GA4 / GTM ids for the consent-gated loader; nil when analytics is off.
  def analytics_ids
    gtm = Setting.get("analytics.gtm_id").presence
    ga = Setting.get("analytics.ga_measurement_id").presence
    { gtm: gtm, ga: (ga unless gtm) } if gtm || ga
  end

  # schema.org data for search engines. Only drawn on pages that are open to indexing.
  def json_ld(data)
    return unless seo_indexable?
    tag.script(raw({ "@context" => "https://schema.org" }.merge(data).to_json.gsub("</", "<\\/")), type: "application/ld+json")
  end

  # Home › … › this page. crumbs: [[name, url], …]; the last one is the page itself.
  def breadcrumb_ld(crumbs)
    json_ld("@type" => "BreadcrumbList", "itemListElement" => crumbs.each_with_index.map do |(name, url), i|
      { "@type" => "ListItem", "position" => i + 1, "name" => name, "item" => url }
    end)
  end

  # A ranked list of sites (boards, categories, countries). first: the position of sites[0].
  def site_list_ld(name, sites, first: 1)
    json_ld("@type" => "ItemList", "name" => name, "itemListOrder" => "https://schema.org/ItemListOrderAscending",
            "itemListElement" => sites.first(50).each_with_index.map do |s, i|
              { "@type" => "ListItem", "position" => first + i, "name" => s.domain, "url" => site_url(id: s.domain) }
            end)
  end
end
