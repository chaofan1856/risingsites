# Re-runs SiteClassifier on stored names and descriptions (nothing is fetched): category and
# finer topic (subcategory),
# gambling flag, and placeholder pages. Run after a crawl, or whenever the rules change.
# Hand-checked sites (db/data/sites.json) keep their category and are never flagged.
#   bin/rails runner script/reclassify.rb
$stdout.sync = true
hand_checked = JSON.parse(File.read(Rails.root.join("db/data/sites.json"))).keys.to_set
changes = Hash.new(0)
checked = 0

# Sites their owners have edited are left as the owner set them.
Site.where.not(crawled_at: nil).where(claimed_at: nil, reviewed_at: nil).select(:id, :domain, :name, :description, :category, :subcategory, :spam, :listed, :adult).find_in_batches(batch_size: 5_000) do |batch|
  Site.transaction do
    batch.each do |s|
      checked += 1
      attrs = {}
      if hand_checked.include?(s.domain)
        # Hand-checked: category stays, only the finer topic is worked out.
        sub = SiteClassifier.subcategory(s.category, [s.name, s.description].compact.join(" "))
        s.update_columns(subcategory: sub) if sub != s.subcategory
        next
      end
      # Names and descriptions stored before entities were decoded (&eacute; …).
      %i[name description].each do |f|
        v = s[f]
        next unless v&.match?(/&[#a-z0-9]+;/i)
        attrs[f] = s[f] = Nokogiri::HTML5.fragment(v).text.strip
      end
      text = [s.name, s.description].compact.join(" ")
      attrs[:adult] = true if !s.adult && HomepageCrawl.adult_text?(s.name, s.domain, s.description)
      cat = SiteClassifier.category(s.domain, text)
      attrs[:category] = cat if cat != s.category
      sub = SiteClassifier.subcategory(cat, text)
      attrs[:subcategory] = sub if sub != s.subcategory
      spam = SiteClassifier.gambling?(s.domain, text)
      attrs[:spam] = spam if spam != s.spam
      attrs[:listed] = false if s.listed && SiteClassifier.placeholder?(s.name, s.description)
      next if attrs.empty?
      attrs.each_key { |k| changes[k] += 1 }
      s.update_columns(attrs)
    end
  end
end

Rails.cache.clear
puts "checked #{checked}: #{changes.to_h}"
# Owner-edited sites keep their category; their finer topic still follows it.
Site.where.not(crawled_at: nil).where("claimed_at IS NOT NULL OR reviewed_at IS NOT NULL").find_each do |s|
  sub = SiteClassifier.subcategory(s.category, [s.name, s.description].compact.join(" "))
  s.update_columns(subcategory: sub) if sub != s.subcategory
end
puts Site.visible.group(:category).count.sort_by { -_2 }.map { |c, n| "#{c} #{n}" }.join(", ")
puts "spam: #{Site.where(spam: true).count}, visible: #{Site.visible.count}"
