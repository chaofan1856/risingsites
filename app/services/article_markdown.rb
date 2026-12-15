# Turns an article body into HTML. A small, safe Markdown: everything is escaped first, so
# no raw HTML gets through. Supported:
#   ## Heading / ### Smaller heading
#   paragraphs (blank line between), **bold**, *italic*, `code`, [text](https://…)
#   - list items, 1. numbered items, > quotes, ``` code blocks ```
#   ![description](https://…/image.png)       an image on its own line
#   {{site github.com}}                        a live card with that site's current figures
class ArticleMarkdown
  Heading = Struct.new(:id, :text)

  attr_reader :headings, :domains

  # site_card: ->(domain) { html } draws the {{site}} cards (the view passes a partial).
  def initialize(body, site_card: nil)
    @body = body.to_s.gsub("\r\n", "\n")
    @site_card = site_card
    @headings = []
    @domains = []
  end

  def self.domains_in(body) = body.to_s.scan(/^\{\{\s*site\s+([a-z0-9.-]+)\s*\}\}\s*$/i).flatten.map(&:downcase).uniq

  def to_html
    out = []
    lines = @body.split("\n")
    i = 0
    while i < lines.size
      line = lines[i]
      if line.strip.empty?
        i += 1
      elsif line.start_with?("```")
        code = []
        i += 1
        while i < lines.size && !lines[i].start_with?("```")
          code << lines[i]
          i += 1
        end
        i += 1
        out << "<pre><code>#{esc(code.join("\n"))}</code></pre>"
      elsif (m = line.match(/\A(\#{1,3})\s+(.+)\z/))
        level = m[1].size == 3 ? 3 : 2
        text = m[2].strip
        id = "s#{@headings.size + 1}"
        @headings << Heading.new(id, text) if level == 2
        out << %(<h#{level} id="#{id}">#{inline(text)}</h#{level}>)
        i += 1
      elsif (m = line.strip.match(/\A\{\{\s*site\s+([a-z0-9.-]+)\s*\}\}\z/i))
        domain = m[1].downcase
        @domains << domain
        out << (@site_card&.call(domain) || %(<p><a href="/sites/#{esc(domain)}">#{esc(domain)}</a></p>))
        i += 1
      elsif (m = line.strip.match(/\A!\[([^\]]*)\]\(([^)\s]+)\)\z/)) && safe_url?(m[2])
        out << %(<figure><img src="#{esc(m[2])}" alt="#{esc(m[1])}" loading="lazy">#{"<figcaption>#{esc(m[1])}</figcaption>" if m[1].present?}</figure>)
        i += 1
      elsif line.match?(/\A\s*[-*]\s+/)
        items, i = take(lines, i, /\A\s*[-*]\s+/)
        out << "<ul>#{items.map { |t| "<li>#{inline(t)}</li>" }.join}</ul>"
      elsif line.match?(/\A\s*\d+[.)]\s+/)
        items, i = take(lines, i, /\A\s*\d+[.)]\s+/)
        out << "<ol>#{items.map { |t| "<li>#{inline(t)}</li>" }.join}</ol>"
      elsif line.start_with?(">")
        quote = []
        while i < lines.size && lines[i].start_with?(">")
          quote << lines[i].sub(/\A>\s?/, "")
          i += 1
        end
        out << "<blockquote><p>#{quote.map { |q| inline(q) }.join("<br>")}</p></blockquote>"
      else
        para = []
        while i < lines.size && !lines[i].strip.empty? && !block_start?(lines[i])
          para << lines[i].strip
          i += 1
        end
        out << "<p>#{para.map { |p| inline(p) }.join("<br>")}</p>"
      end
    end
    out.join("\n").html_safe
  end

  private

  def block_start?(line)
    line.start_with?("```", ">", "#") || line.match?(/\A\s*([-*]|\d+[.)])\s+/) || line.strip.match?(/\A\{\{\s*site\s/i)
  end

  def take(lines, i, marker)
    items = []
    while i < lines.size && lines[i].match?(marker)
      items << lines[i].sub(marker, "")
      i += 1
    end
    [ items, i ]
  end

  def esc(s) = ERB::Util.html_escape(s.to_s)

  def safe_url?(url) = url.match?(%r{\A(https?://|/(?!/)|#)}i)

  # Escape first, then add the few inline styles. Code spans are kept out of the other rules.
  def inline(text)
    codes = []
    s = esc(text).gsub(/`([^`]+)`/) { codes << $1; "\u0000#{codes.size - 1}\u0000" }
    s = s.gsub(/\[([^\]]+)\]\(([^)\s]+)\)/) do
      label, url = $1, CGI.unescapeHTML($2)
      next $& unless safe_url?(url)
      external = url.match?(%r{\Ahttps?://}i)
      %(<a href="#{esc(url)}"#{' target="_blank" rel="noopener"' if external}>#{label}</a>)
    end
    s = s.gsub(/\*\*(.+?)\*\*/, '<strong>\1</strong>').gsub(/(?<![*\w])\*(?!\s)(.+?)(?<!\s)\*(?![*\w])/, '<em>\1</em>')
    s.gsub(/\u0000(\d+)\u0000/) { "<code>#{codes[$1.to_i]}</code>" }
  end
end
