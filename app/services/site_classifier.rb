# Rules that turn what a homepage says into a category, and spot gambling sites and
# placeholder pages. Used by HomepageCrawl and by script/reclassify.rb (which re-runs them
# on stored names and descriptions without fetching anything).
module SiteClassifier
  # Checked first: the domain alone says what the site is.
  DOMAIN_RULES = [
    ["gov", /\.(gov|mil)(\.[a-z]{2})?\z|\.gob\.[a-z]{2}\z|\.go\.[a-z]{2}\z|\.gouv\.[a-z]{2}\z|\.govt\.[a-z]{2}\z|\.gv\.at\z|\.gc\.ca\z|\.admin\.ch\z|\.bund\.de\z|\.gov\z|\Agosuslugi\.|\.nic\.in\z|\.gub\.uy\z/],
    ["education", /\.(edu|ac|sch|k12)(\.[a-z]{2})?\z|\.edu\z|\.ac\.[a-z]{2}\z|\Auni-[a-z]|university|universit[aéy]|college|\Aschool|-school\./]
  ].freeze

  WORDS = {
    "ai" => /\b(ai|a\.i\.|gpt|chatgpt|chatbot|llm|genai|machine learning|neural|copilot|ai-powered)\b|artificial intelligence|人工智能|人工知能|인공지능|нейросет|искусственн|inteligencia artificial/,
    "dev" => /speed ?test|antivirus|anti-malware|ad ?block|filter list|broadband|bredband|internet provider|developer|\bapis?\b|\bcode\b|coding|programming|devops|\bhosting|\bcloud\b|\bservers?\b|database|open[- ]source|\bsdk\b|wordpress|plugins?\b|\bgit\b|javascript|python|\bdns\b|\bcdn\b|vps|домен|хостинг|开发者|编程|開発者|プログラミング|개발자|desarrollador/,
    "design" => /\bdesign|\bfonts?\b|\bicons?\b|templates?|illustration|mockup|stock (photo|image)|wallpaper|vector|graphic|photo edit|logo maker|设计|素材|壁纸|デザイン|素材|디자인|дизайн|diseño/,
    "productivity" => /productivity|\bnotes?\b|calendar|\btasks?\b|project management|\bpdf\b|convert(er)?\b|translat|\bemail\b|\bwebmail|document|\bforms?\b|survey|\bcrm\b|spreadsheet|\bdrive\b|storage|file shar|download manager|vpn|password|翻译|网盘|邮箱|メール|翻訳|번역|메일|почта|перевод|traductor|correo/,
    "finance" => /gold price|giá vàng|precio del oro|\bbank|financ|invest|\bstocks?\b|trading|crypto|bitcoin|blockchain|\bloans?\b|insurance|credit card|\btax(es)?\b|exchange rate|mortgage|payments?\b|wallet|brokerage|forex|金融|银行|保险|股票|理财|証券|銀行|保険|은행|증권|보험|банк|кредит|страхов|инвест|seguros?|banco|finanzas/,
    "ecommerce" => /\bsklep|boutique|magasin|loja|одежд|\bshop|\bstore\b|buy online|\bdeals?\b|marketplace|fashion|clothing|shoes|furniture|retail|online shopping|coupons?|discount|\bsale\b|order online|free shipping|购物|商城|网购|特价|优惠|价格|通販|価格|買い物|ショッピング|쇼핑|최저가|магазин|купить|скидк|tienda|comprar|ofertas/,
    "education" => /universit|college|\bschool|education|\blearn|course|student|academy|tutorial|dictionary|research|journal|library|homework|exam|textbook|\bquiz|lesson|teacher|大学|学校|教育|学习|考试|作业|学習|試験|대학|학교|교육|университет|школ|учеб|образован|гдз|universidad|escuela|educaci/,
    "media" => /actualit|\bactus\b|nouvelles|wiadomości|notícias|fanfic|stories|histórias|\bblog posts\b|\bnews\b|magazine|\btv\b|video|movie|\bfilms?\b|music|radio|stream|podcast|\bsports?\b|football|soccer|anime|manga|series|novel|comics?|celebrity|entertainment|weather|新闻|新聞|资讯|视频|直播|小说|漫画|影视|电影|音乐|ニュース|動画|映画|音楽|뉴스|동영상|영화|음악|новост|видео|фильм|музык|сериал|noticias|periódico|películas|música|zeitung|nachrichten/,
    "social" => /social network|community|\bforums?\b|dating|\bchat\b|friends|messenger|\bblogs?\b|q&a|question and answer|meet people|社区|论坛|社交|交友|コミュニティ|掲示板|커뮤니티|게시판|сообществ|форум|знакомств|comunidad|foro/,
    "games" => /solitaire|\bchess\b|card games?|crossword|sudoku|\bjeux\b|\bgry\b|jogos|\bgames?\b|gaming|\bplay (online|free|now)\b|esports|\bmods?\b|minecraft|roblox|steam|puzzle|arcade|游戏|ゲーム|게임|игр|juegos/,
    "travel" => /touris|turismo|bike routes?|camping|travel|\bhotels?\b|flights?|booking|\btrips?\b|\btours?\b|airlines?|vacation|car rental|\bmaps?\b|railway|train tickets|airport|旅游|旅行|机票|酒店|地图|旅行|ホテル|地図|여행|호텔|지도|путешеств|отел|авиабилет|viajes|hoteles|vuelos/,
    "health" => /health|medical|doctor|clinic|hospital|pharmacy|medicine|fitness|\bdiet|wellness|nutrition|symptoms?|医院|健康|医疗|药|医療|病院|건강|병원|здоровь|врач|медицин|аптек|salud|médico|farmacia/,
    "gov" => /government|ministry|ministerio|gobierno|governo|kementerian|municipal|city council|public service|official portal|政府|政务|部门|官方|省政府|市政府|政府機関|省庁|정부|공공|правительств|министерств|госуслуг|администрац/
  }.freeze

  GAMBLING = /satta|matka(?!t)|kalyan ?(matka|chart|result|night|panel|jodi)|casino|\bslots?\b|slot gacor|gacor|togel|\bjudi\b|baccarat|jackpot|1xbet|\bbetting\b|sportsbook|lottery|lotto|bookmaker|roulette|apostas|bet365|\bmostbet|melbet|\b1win\b|dafabet|betway|sbobet|\bpkv\b|aviator game|\btoto\b|казино|ставки на спорт|букмекер|博彩|赌场|赌博|彩票|时时彩|カジノ|토토|카지노|도박|바카라|슬롯|apuestas/
  # Gambling words that show up squashed into domain names (mawartoto, 1x-cricketwin, slot88).
  GAMBLING_DOMAIN = /toto(?=\d|-|\z)|mawartoto|olxtoto|togel|gacor|casino|kasino|judi(?!c)|slot(s|\d|gacor|online)|1xbet|\A1x-|1win|cricketwin|bet\d{2,}|\d{2,}bet|betting|sportsbook|baccarat|jackpot|satta|matka(?!t)|lottery|lotto/
  # Placeholder and parked pages: not a real website yet.
  PLACEHOLDER = /domain (is |may be )?for sale|what is this domain|buy this domain|this domain is (parked|for sale)|parked (free|domain)|domain parking|\Acoming soon\z|under construction|welcome to nginx|apache2? .*default page|\Ait works!?\z|test page for|\Aindex of \/|default web ?site page|account (has been )?suspended|\Afuture home of|website (is )?coming soon|\A(cpanel|plesk|webmail)\z|\Adomain (information|parked)\z|\Asuspended domain\z|\Aiis windows server\z|\Adefault page\z|\A\S+\.[a-z]{2,}(\.[a-z]{2})? is (now )?for sale|域名出售|该域名|ドメイン.*販売/

  module_function

  def category(domain, text)
    DOMAIN_RULES.each { |cat, re| return cat if domain.match?(re) }
    t = text.to_s.downcase
    scores = WORDS.transform_values { |re| t.scan(re).size }
    best, n = scores.max_by { |_, v| v }
    n.to_i.positive? ? best : "other"
  end

  def gambling?(domain, text) = "#{domain} #{text}".downcase.match?(GAMBLING) || (domain.split(".").first.to_s.downcase.match?(GAMBLING_DOMAIN) && !domain.match?(DOMAIN_RULES.assoc("gov")[1]))

  def placeholder?(title, description)
    [title, description].compact.any? { |s| s.strip.downcase.match?(PLACEHOLDER) }
  end
end
