# The tools a homepage says it is built with or loads, from its HTML.
module TechScan
  SIGNATURES = {
    # how it is built
    "WordPress" => %w[/wp-content/ /wp-includes/], "Shopify" => %w[cdn.shopify.com/s/ cdn.shopify.com/shopifycloud], "Wix" => %w[static.wixstatic.com static.parastorage.com],
    "Squarespace" => %w[static1.squarespace.com assets.squarespace.com], "Webflow" => %w[data-wf-site website-files.com], "Framer" => %w[framerusercontent.com],
    "Ghost" => [ 'content="ghost ' ], "Drupal" => [ 'content="drupal ', "/sites/default/files/" ], "Magento" => %w[text/x-magento-init], "WooCommerce" => %w[/plugins/woocommerce/],
    "Next.js" => %w[/_next/static/], "Nuxt" => %w[/_nuxt/], "Gatsby" => %w[id="___gatsby"], "Astro" => %w[/_astro/],
    # statistics
    "Google Analytics" => %w[googletagmanager.com/gtag/js google-analytics.com/], "Google Tag Manager" => %w[googletagmanager.com/gtm.js googletagmanager.com/ns.html],
    "Microsoft Clarity" => %w[clarity.ms/tag], "Hotjar" => %w[static.hotjar.com], "Plausible" => %w[plausible.io/js], "PostHog" => %w[posthog.com/static i.posthog.com],
    "Mixpanel" => %w[cdn.mxpnl.com], "Segment" => %w[cdn.segment.com], "Amplitude" => %w[cdn.amplitude.com], "Baidu Tongji" => %w[hm.baidu.com], "Yandex Metrica" => %w[mc.yandex.ru],
    # advertising
    "Google Ads" => %w[googleadservices.com gtag/js?id=aw-], "Google AdSense" => %w[pagead2.googlesyndication.com], "Meta Pixel" => %w[connect.facebook.net facebook.com/tr?],
    "TikTok Pixel" => %w[analytics.tiktok.com], "LinkedIn Insight" => %w[snap.licdn.com], "Microsoft Ads" => %w[bat.bing.com],
    # talking to customers
    "Intercom" => %w[widget.intercom.io js.intercomcdn.com], "Crisp" => %w[client.crisp.chat], "Zendesk" => %w[static.zdassets.com], "HubSpot" => %w[js.hs-scripts.com js.hsforms.net],
    "Tawk.to" => %w[embed.tawk.to], "Drift" => %w[js.driftt.com], "Klaviyo" => %w[static.klaviyo.com], "Mailchimp" => %w[list-manage.com chimpstatic.com]
  }.freeze

  def self.call(html)
    text = html.to_s.downcase
    SIGNATURES.select { |_, marks| marks.any? { |m| text.include?(m) } }.keys
  end
end
