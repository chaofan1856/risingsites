# Which sites are good enough to be named in the weekly report, which is published without
# anyone looking at it first. Stricter than the boards, and only for the report: it hides
# nothing elsewhere. A site approved in the console or claimed by its owner always passes.
module ReportQuality
  MIN_DESCRIPTION = 8
  OFFENSIVE = /fagg?ot|nigg(?:er|a)|\bbooty\b|\bkike\b|\btrann(?:y|ies)\b/i
  # Stock phrases of machine-spun Chinese filler; real sites don't use two of them to say what they are.
  FILLER = /结合自身(?:的)?实际情况|总体来看|综上所述|选择最适合自己的|值得注意的是|让人食欲大增/
  # Seven or more consonant-vowel pairs in a row: names made up by a script (mulewosizeseha.com).
  RANDOM_NAME = /\A(?:[bcdfghjklmnpqrstvwxz][aeiouy]){7,}\z/

  module_function

  def ok?(site)
    return true if site.board_approved || site.claimed_at
    description = site.description.to_s.strip
    text = "#{site.domain} #{site.name} #{description}"
    description.size >= MIN_DESCRIPTION && !description.match?(Site::JUNK_NAME_RE) && !text.match?(OFFENSIVE) && !HomepageCrawl.adult_text?(site.name, site.domain, description) &&
      description.scan(FILLER).uniq.size < 2 && !label(site).match?(RANDOM_NAME) && !stuffed?(description)
  end

  # The same site under several endings (nixys.io, nixys.ru) is named once.
  def label(site) = site.domain.delete_prefix("www.").split(".").first

  # A row of search terms instead of a description: many short parts, most starting alike.
  def stuffed?(description)
    parts = description.split(/[,，、;；|_]/).map(&:strip).reject(&:empty?)
    return false if parts.size < 8
    parts.group_by { |p| p.downcase[0, 3] }.values.map(&:size).max > parts.size / 2
  end
end
