# Re-runs SiteClassifier on stored names and descriptions (nothing is fetched): category and
# finer topic (subcategory),
# gambling flag, and placeholder pages. Run after a crawl, or whenever the rules change.
# Hand-checked sites (db/data/sites.json) keep their category and are never flagged.
#   bin/rails runner script/reclassify.rb
$stdout.sync = true
hand_list = JSON.parse(File.read(Rails.root.join("db/data/sites.json")))
hand_checked = hand_list.keys.to_set
changes = Hash.new(0)
checked = 0

# Sites their owners have edited are left as the owner set them.
Site.where.not(crawled_at: nil).where(claimed_at: nil, reviewed_at: nil).select(:id, :domain, :name, :description, :category, :subcategory, :spam, :listed, :adult).find_in_batches(batch_size: 5_000) do |batch|
  Site.transaction do
    batch.each do |s|
      checked += 1
      attrs = {}
      if hand_checked.include?(s.domain)
        # Hand-checked: the category is the one in the list (when it gives one); only the
        # finer topic is worked out from the text.
        cat = hand_list.dig(s.domain, "category").presence_in(Site::CATEGORIES) || s.category
        sub = SiteClassifier.subcategory(cat, [s.name, s.description].compact.join(" "))
        hand = { category: cat, subcategory: sub }.reject { |k, v| s[k] == v }
        hand.each_key { |k| changes[k] += 1 }
        s.update_columns(hand) if hand.any?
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
# Sites their owners claimed, or that were looked at in the admin, keep a category a person
# chose. "Other" is not a choice (approving a batch of sites for the boards marks them
# reviewed too), so a reviewed site still in "other" takes the list's category or the
# classifier's. Owner-claimed sites are never changed. The finer topic always follows.
upgraded = 0
Site.where.not(crawled_at: nil).where("claimed_at IS NOT NULL OR reviewed_at IS NOT NULL").find_each do |s|
  text = [s.name, s.description].compact.join(" ")
  cat = s.category
  if s.claimed_at.nil? && cat == "other"
    cat = hand_list.dig(s.domain, "category").presence_in(Site::CATEGORIES) || SiteClassifier.category(s.domain, text)
    upgraded += 1 if cat != "other"
  end
  sub = SiteClassifier.subcategory(cat, text)
  s.update_columns(category: cat, subcategory: sub) if cat != s.category || sub != s.subcategory
end
puts "reviewed sites moved out of other: #{upgraded}"
puts Site.visible.group(:category).count.sort_by { -_2 }.map { |c, n| "#{c} #{n}" }.join(", ")
puts "spam: #{Site.where(spam: true).count}, visible: #{Site.visible.count}"
