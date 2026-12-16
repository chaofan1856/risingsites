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
    "dev" => /провайдер|internetprovider|電信|电信|телеком|markdown|杀毒|毒霸|antivirus|cybersecurity|endpoint|routing registry|internet service|wi-?fi|website builder|web hosting|glasfaser|fiber internet|fibre|光回線|光纤|宽带|speed ?test|antivirus|anti-malware|ad ?block|filter list|broadband|bredband|internet provider|developer|\bapis?\b|\bcode\b|coding|programming|devops|\bhosting|\bcloud\b|\bservers?\b|database|open[- ]source|\bsdk\b|wordpress|plugins?\b|\bgit\b|javascript|python|\bdns\b|\bcdn\b|vps|домен|хостинг|开发者|编程|開発者|プログラミング|개발자|desarrollador/,
    "design" => /clipart|clip art|fotografie|photograph|カメラ|摄影|\bdesign|\bfonts?\b|\bicons?\b|templates?|illustration|mockup|stock (photo|image)|wallpaper|vector|graphic|photo edit|logo maker|设计|素材|壁纸|デザイン|素材|디자인|дизайн|diseño/,
    "productivity" => /alarm clock|timer|stopwatch|backup|clipboard|online tools?|browser\b|übersetz|traduction|tradução|çeviri|e-?mail|productivity|\bnotes?\b|calendar|\btasks?\b|project management|\bpdf\b|convert(er)?\b|translat|\bemail\b|\bwebmail|document|\bforms?\b|survey|\bcrm\b|spreadsheet|\bdrive\b|storage|file shar|download manager|vpn|password|翻译|网盘|邮箱|メール|翻訳|번역|메일|почта|перевод|traductor|correo/,
    "finance" => /spaar|sparen|lønsystem|lønseddel|payroll|faturação|fatura|invoic|crowdfund|raise money|dapp|defi|web3|sparkasse|versicherung|banque|assurance|bourse|seguro|banka|sigorta|borsa|kredi|kredit|ubezpiecz|\bbanco\b|börse|aktien|ipoteca|hypothek|贷款|基金|信用卡|ローン|カード|투자|대출|gold price|giá vàng|precio del oro|\bbank|financ|invest|\bstocks?\b|trading|crypto|bitcoin|blockchain|\bloans?\b|insurance|credit card|\btax(es)?\b|exchange rate|mortgage|payments?\b|wallet|brokerage|forex|金融|银行|保险|股票|理财|証券|銀行|保険|은행|증권|보험|банк|кредит|страхов|инвест|seguros?|banco|finanzas/,
    "ecommerce" => /apparel|footwear|خرید|فروشگاه|تخفیف|beauty products|cosmetics|makeup|maquillaje|maquiagem|kosmetik|kaufen|günstig|versandkostenfrei|acheter|livraison gratuite|\bcompre\b|frete grátis|mağaza|alışveriş|satın al|acquista|negozio|vásárol|webshop|nákup|obchod|mobilya|möbel|meuble|groceries|supermarket|supermercado|\bsklep|boutique|magasin|loja|одежд|\bshop|\bstore\b|buy online|\bdeals?\b|marketplace|fashion|clothing|shoes|furniture|retail|online shopping|coupons?|discount|\bsale\b|order online|free shipping|购物|商城|网购|特价|优惠|价格|通販|価格|買い物|ショッピング|쇼핑|최저가|магазин|купить|скидк|tienda|comprar|ofertas/,
    "education" => /egyetem|ammattikorkeakoulu|інститут|політехн|університет|koulutus|oppimi|synonym|antonym|kurs|kursy|onderwijs|utbildning|vzdělávání|học|học tập|giáo dục|pendidikan|belajar|institut|instituto|wörterbuch|dictionnaire|diccionario|dicionário|ordbog|słownik|sözlük|schule|école|escola|okul|üniversite|universität|hochschule|ausbildung|bildung|\bformation\b|enseignement|ensino|eğitim|wiki|encyclop|enciclop|universit|college|\bschool|education|\blearn|course|student|academy|tutorial|dictionary|research|journal|library|homework|exam|textbook|\bquiz|lesson|teacher|大学|学校|教育|学习|考试|作业|学習|試験|대학|학교|교육|университет|школ|учеб|образован|гдз|universidad|escuela|educaci/,
    "media" => /uutis|sanomalehti|deník|صحيفة|الإخبارية|yayın akışı|canlı yayın|\bdizi\b|телеканал|трансляци|прямом эфире|béisbol|beisbol|baseball|\bmlb\b|\bnfl\b|\bnhl\b|hockey|deportes|deportiva?o?s?|xeberler|xəbərlər|správy|zprávy|novinky|vijesti|novice|naujienos|uudised|ziare|știri|hírek|television|televisión|televizija|fri tv|blog|thoughts, stories|nyheter|nyheterna|senaste|nieuws|zpravodajství|wiadomości|tin tức|berita|ειδήσεις|новини|haberler|journalism|medio de comunicación|periodismo|tecnolog(ía|ia|y news)|tech news|âm nhạc|bài hát|lagu|muziek|musik|película|filmy|meteo|météo|wetter|previsioni del tempo|погода|天气|天気|날씨|hava durumu|аниме|truyện|cinema|kino|haber|son dakika|notizie|giornale|jornal|aktuell|zeitschrift|revista|gazete|nieuws|tidning|uutiset|zprávy|tin tức|ข่าว|أخبار|\bclub\b|fussball|fútbol|futebol|futbol|calcio|actualit|\bactus\b|nouvelles|wiadomości|notícias|\bblog posts\b|\bnews\b|magazine|\btv\b|video|movie|\bfilms?\b|music|radio|stream|podcast|\bsports?\b|football|soccer|anime|manga|series|comics?|celebrity|entertainment|weather|新闻|新聞|资讯|视频|直播|漫画|影视|电影|音乐|ニュース|動画|映画|音楽|뉴스|동영상|영화|음악|новост|видео|фильм|музык|сериал|noticias|periódico|películas|música|zeitung|nachrichten/,
    "social" => /célibataires|знакомиться|mastodon|fediverse|\bwikis?\b|comunidade|gemeinschaft|topluluk|social network|community|\bforums?\b|dating|\bchat\b|friends|messenger|\bblogs?\b|q&a|question and answer|meet people|社区|论坛|社交|交友|コミュニティ|掲示板|커뮤니티|게시판|сообществ|форум|знакомств|comunidad|foro/,
    "games" => /ajedrez|playstation|nintendo|три в ряд|mafiaspill|spill|hry|oyun|trò chơi|permainan|pachinko|パチスロ|スロット|tippspiel|solitaire|\bchess\b|card games?|crossword|sudoku|\bjeux\b|\bgry\b|jogos|\bgames?\b|gaming|\bplay (online|free|now)\b|esports|\bmods?\b|minecraft|roblox|steam|puzzle|arcade|游戏|ゲーム|게임|игр|juegos/,
    "travel" => /cruises?|kreuzfahrt|schiffsreise|\bbus\b|transit|timetable|fahrplan|rozkład|horaires? de bus|public transport|museum|museo|musée|müze|\breise|voyage|viagem|seyahat|\botel\b|unterkunft|hébergement|ferienwohnung|touris|turismo|bike routes?|camping|travel|\bhotels?\b|flights?|booking|\btrips?\b|\btours?\b|airlines?|vacation|car rental|\bmaps?\b|railway|train tickets|airport|旅游|旅行|机票|酒店|地图|旅行|ホテル|地図|여행|호텔|지도|путешеств|отел|авиабилет|viajes|hoteles|vuelos/,
    "books" => /e-?books?|ebook|read (books )?online|epub|\bbooks\b|bookstore|book publisher|publishing house|novels?|fiction|fanfic|light novel|webnovel|audiobooks?|livros?|libros?|livres|bücher|buch\b|knihy|knih|książ|kitap|sách|truyện|книг|библиотек|литератур|роман|романы|novela|romance|histórias|小说|書籍|书城|阅读|読書|小説|電子書籍|책|소설|웹소설/,
    "food" => /recipes?|cooking|cook\b|baking|restaurants?|food delivery|order food|takeaway|cuisine|dining|chef|wine|coffee|rezept|kochen|recette|cuisine|ricett|receita|receta|przepis|recept|συνταγ|công thức|resep|菜谱|食谱|美食|外卖|餐厅|レシピ|料理|グルメ|레시피|요리|맛집|배달|рецепт|кулинар|доставка еды|ресторан/,
    "auto" => /\bcars?\b|vehicles?|automotive|automobile|motorcycles?|motorbikes?|scooters?|electric vehicle|\bev\b|car dealer|used cars|auto parts|spare parts|tyres?|tires|carros|coches|voitures|fahrzeug|otomobil|xe máy|ô tô|mobil bekas|汽车|二手车|車種|自動車|中古車|バイク|자동차|중고차|автомобил|авто\b|мотоцикл|запчаст/,
    "jobs" => /\bjobs?\b|careers?|vacanc|hiring|job (search|board|offers)|recruit|resume|\bcv\b|freelanc|remote work|earn money|side hustle|empleos?|emploi|stellenangebote|jobbörse|vagas|offerte di lavoro|iş ilan|praca|работа|вакансии|заработ|招聘|求职|兼职|求人|転職|副業|채용|구인|알바/,
    "realestate" => /nemovitost|เช่า|คอนโด|недвижимост|nieruchomo|\bemlak|bất động sản|real estate|realtor|property|properties|homes? for sale|for rent|apartments?|rental|immobili|imóveis|inmobiliari|immobilière|emlak|nieruchomo|nhà đất|bất động sản|房产|房地产|租房|二手房|不動産|賃貸|부동산|매물|недвижимост|аренда квартир|квартир/,
    "health" => /self-care|selfcare|autoconhecimento|bem-viver|mental health|meditation|gesundheit|\barzt|apotheke|santé|médecin|pharmacie|saúde|sağlık|eczane|zdrowie|beauté|health|medical|doctor|clinic|hospital|pharmacy|medicine|fitness|\bdiet|wellness|nutrition|symptoms?|医院|健康|医疗|药|医療|病院|건강|병원|здоровь|врач|медицин|аптек|salud|médico|farmacia/,
    "gov" => /ayuntamiento|municipality|municipio|prefeitura|stadtverwaltung|\bmairie\b|comune di|міська рада|department of state|state department|federal government|legislat|parliament|regulat(ory|ion) authority|autorité de régulation|police|polizei|bundeskriminalamt|bundesamt|ministère|ministério|bakanlığı|belediye|stadt |préfecture|government|ministry|ministerio|gobierno|governo|kementerian|municipal|city council|public service|official portal|政府|政务|部门|官方|省政府|市政府|政府機関|省庁|정부|공공|правительств|министерств|госуслуг|администрац/,
    # Companies and business services: corporate sites, B2B, jobs, real estate, logistics,
    # advertising, hardware makers. Last, so a more specific category wins a tie.
    "business" => /法律|律师|弁護士|변호사|юрист|abogad|anwalt|avocat|\bcompany\b|corporate|corporation|enterprise|\bb2b\b|business (services|solutions|software)|consult(ing|ancy|ants?)|staffing|logistics|freight|shipping (company|services)|courier|manufactur|\bmaker\b|industrial|semiconductor|electronics|hardware|printers?|networking (hardware|equipment)|wholesale|supplier|advertising|\bad ?tech\b|\bad serving\b|programmatic|publishers?|marketing|\bagency\b|law firm|lawyers?|attorneys?|accounting|machinery|construction|engineering|energy company|aluminium|steel|automotive|car (dealer|sales)|auctions?|有限公司|公司|企业|集团|物流|快递|广告|制造|工业|批发|会社|企業|物流|広告|メーカー|회사|기업|광고|компани|логистик|реклам|производ|завод|empresa|logística|publicidad|unternehmen|gmbh|\bag\b|spedition|werbung|entreprise|publicité|şirket|lojistik|reklam/,
  }.freeze

  # Finer topics inside each category, tried on the same homepage text. A site gets the topic
  # with the most hits, or none when nothing fits.
  # Broad words that say little on their own ("software" is on every kind of site). They
  # decide only when none of the words above matched, so they never pull a site out of a
  # category it already fits; they just keep it out of "other".
  FALLBACK_WORDS = {
    "dev" => /telecom|mobile operator|mobile network|\bisp\b|operating system|\blinux\b|\bandroid\b|\bapk\b|\bsoftware\b|domain names?|domain registration|registrar|cyber|data security|web security|network security|security software/,
    "business" => /parcels?|package tracking|shipments?|\bcargo\b|\benergy\b|solar|renewable|electricity|charity|nonprofit|non-profit|\bngo\b|foundation/,
    "media" => /\btickets?\b|ticketing|\bconcerts?\b|\bfestivals?\b/,
    "health" => /pregnan|parenting|fertility/
  }.freeze

  SUBCATEGORIES = {
    "ai" => {
      "chat" => /chatbot|chatgpt|\bchat\b|assistant|companion|助手|对话|チャット|챗봇|чат-?бот|asistente/,
      "image" => /image|photo|picture|\bart\b|avatar|video|animation|图片|绘画|视频|画像|動画|이미지|영상|изображен|видео|imagen/,
      "writing" => /writ|essay|copywrit|paraphras|grammar|text\b|写作|文案|论文|ライティング|글쓰기|текст|escrit|redacci/,
      "code" => /\bcode\b|coding|developer|programming|copilot|编程|代码|コード|코딩|код\b/
    },
    "dev" => {
      "hosting" => /hosting|\bcloud\b|servers?|vps|\bcdn\b|\bdns\b|domains?|registr|хостинг|домен|主机|云服务|域名|サーバー|ドメイン|호스팅|도메인/,
      "code" => /\bcode\b|\bgit\b|programming|developer|\bapis?\b|\bsdk\b|javascript|python|open[- ]source|packages?|npm|开发者|编程|開発|プログラミング|개발자|разработчик/,
      "security" => /cyber|antivirus|anti-malware|security|firewall|malware|zero trust|endpoint|杀毒|毒霸|安全|セキュリティ|보안|безопасност|антивирус|seguridad/,
      "network" => /telecom|mobile (operator|carrier|network)|wireless carrier|cable provider|satellite internet|network operator|\bcarrier\b|оператор связи|телеком|通信|運営会社|통신사|broadband|internet (provider|service)|fib(er|re)|glasfaser|speed ?test|\bisp\b|wi-?fi|routing|宽带|光纤|光回線|провайдер|bredband/,
      "software" => /operating system|app store|app download|android app|client software|software|download|freeware|\bapps? for\b|drivers?|软件|下载|ソフト|소프트웨어|программ/,
      "builder" => /website builder|wordpress|\bcms\b|plugins?|themes?|建站|ホームページ作成/
    },
    "design" => {
      "photo" => /photo|stock|camera|fotografie|摄影|写真|사진|фото/,
      "fonts" => /fonts?|icons?|typeface|字体|图标|フォント|アイコン|폰트|шрифт/,
      "templates" => /templates?|mockup|vector|illustration|素材|模板|テンプレート|템플릿|шаблон/,
      "wallpaper" => /wallpaper|壁纸|壁紙|배경화면|обои/,
      "tools" => /design tool|editor|logo maker|prototype|whiteboard|在线设计|编辑器/
    },
    "productivity" => {
      "email" => /e-?mail|webmail|inbox|邮箱|メール|메일|почта|correo/,
      "docs" => /\bpdf\b|document|convert|spreadsheet|\bforms?\b|survey|文档|转换|ドキュメント|문서|документ/,
      "translate" => /translat|übersetz|traduc|tradução|çeviri|翻译|翻訳|번역|перевод/,
      "storage" => /storage|\bdrive\b|file shar|upload|transfer|file host|网盘|ストレージ|클라우드|хранилищ/,
      "privacy" => /location sharing|vpn|password|proxy|密码|パスワード|비밀번호|парол/,
      "planning" => /notes?\b|tasks?\b|calendar|to-?do|project management|\bcrm\b|helpdesk|笔记|日程|タスク|일정|задач/
    },
    "finance" => {
      "banking" => /\bbank|banque|banco|sparkasse|spaar|银行|銀行|은행|банк/,
      "crypto" => /crypto|bitcoin|blockchain|\bnft|web3|defi|dapp|token|币|仮想通貨|암호화폐|крипт/,
      "investing" => /stocks?\b|invest|trading|forex|brokerage|\bfunds?\b|aktien|börse|bourse|borsa|股票|基金|証券|증권|инвест|бирж/,
      "insurance" => /insurance|versicherung|assurance|seguros?|sigorta|ubezpiecz|保险|保険|보험|страхов/,
      "payments" => /payments?|\bpay\b|wallet|transfer money|tips|支付|決済|결제|оплат|платеж/,
      "loans" => /\bloans?\b|credit|mortgage|kredi|贷款|ローン|대출|кредит|préstamo|hipoteca/,
      "accounting" => /\btax|accounting|payroll|invoic|bookkeeping|lønsystem|faturação|税|会计|会計|세금|налог|бухгалтер/,
      "fundraising" => /crowdfund|raise money|fundrais|donat|众筹|募金|모금|сбор средств/
    },
    "ecommerce" => {
      "marketplace" => /marketplace|\bmall\b|online shopping|商城|平台|电商|通販|쇼핑몰|маркетплейс/,
      "fashion" => /fashion|clothing|shoes|apparel|beauty|cosmetics|makeup|jewel|kosmetik|服装|服饰|鞋|美妆|ファッション|コスメ|패션|화장품|одежд|обув|косметик|moda|ropa/,
      "electronics" => /smartphones?|computer maker|device maker|security cameras|doorbells?|electronics|phones?\b|laptops?|gadgets?|appliances?|数码|家电|手机|家電|전자|электроник|техник/,
      "home" => /furniture|home decor|garden|seeds|möbel|meuble|mobilya|家居|家具|园艺|インテリア|가구|мебел|muebles/,
      "grocery" => /grocer|supermarket|supermercado|organic food|超市|生鲜|スーパー|продукт/,
      "deals" => /deals?\b|coupons?|discount|price comparison|cashback|比价|优惠|特价|クーポン|최저가|скидк|cupón|ofertas/
    },
    "education" => {
      "homework" => /homework|гдз|решебник|textbook|\bexams?\b|quiz|test prep|answers|作业|题库|考试|宿題|試験|숙제|시험|домашн|ответ/,
      "courses" => /course|academy|tutorial|lessons?|learn|mooc|kurs|curso|课程|講座|강의|курс|урок/,
      "language" => /dictionary|vocabulary|grammar|synonym|antonym|language learning|wörterbuch|dictionnaire|diccionario|词典|辞書|사전|словар/,
      "university" => /universit|college|hochschule|大学|대학|университет|universidad/,
      "reference" => /genealogy|family history|research organization|wiki|encyclop|enciclop|research|journal|library|science|data and analysis|百科|研究|論文|연구|энциклопед|исследован/
    },
    "books" => {
      "ebooks" => /e-?books?|read (books )?online|epub|digital library|электронн|читать онлайн|电子书|電子書籍|전자책/,
      "novels" => /novels?|fiction|romance|fanfic|webnovel|小说|小説|소설|роман|novela|truyện/,
      "bookstore" => /bookstore|publisher|editora|verlag|livros|书店|出版|書店|출판|книжн|издательств|librería/,
      "reviews" => /book reviews?|ratings|hodnocení knih|书评|読書メーター|서평|рецензи/
    },
    "media" => {
      "news" => /\bnews|xeberler|xəbərlər|správy|zprávy|novinky|vijesti|naujienos|uudised|știri|hírek|nyheter|nieuws|nachrichten|noticias|notícias|nouvelles|actualit|haber|tin tức|berita|новост|новини|ειδήσεις|新闻|新聞|资讯|ニュース|뉴스|journalism|periodismo|zeitung|giornale|jornal/,
      "video" => /video|television|televisión|televizija|movies?|\bfilms?\b|series|\btv\b|stream|cinema|kino|película|视频|影视|电影|直播|動画|映画|동영상|영화|видео|фильм|сериал/,
      "music" => /music|songs?|radio|podcast|lyrics|âm nhạc|bài hát|musik|muziek|音乐|音楽|음악|музык|música/,
      "sports" => /\bsports?\b|\bliga\b|\bleague\b|estadísticas|béisbol|beisbol|baseball|\bmlb\b|\bnfl\b|\bnhl\b|hockey|deportes|deportiv|football|soccer|fussball|fútbol|futebol|calcio|basketball|nba|cricket|体育|足球|スポーツ|스포츠|спорт/,
      "anime" => /anime|manga|comics?|webtoon|漫画|动漫|アニメ|マンガ|만화|웹툰|аниме|манга/,
      "weather" => /weather|meteo|météo|wetter|погода|天气|天気|날씨|hava durumu|clima/,
      "tech" => /tecnolog|technology|tech news|gadgets?|科技|テクノロジー|기술|технолог/
    },
    "social" => {
      "forum" => /forums?|q&a|questions?|board|community|论坛|社区|掲示板|게시판|커뮤니티|форум|foro/,
      "network" => /social network|followers|mastodon|fediverse|share (photos|moments)|社交|ソーシャル|소셜|социальн/,
      "dating" => /dating|meet people|singles|交友|婚恋|出会い|데이트|знакомств|citas/,
      "chat" => /\bchat|messenger|messaging|聊天|チャット|채팅|мессенджер/
    },
    "games" => {
      "browser" => /play (online|free|now)|browser games?|html5|online games?|solitaire|chess|sudoku|crossword|puzzle|小游戏|ブラウザゲーム/,
      "pc" => /steam|playstation|\bps5\b|xbox|nintendo|pc games?|consoles?|game store|epic games/,
      "mobile" => /mobile games?|android games?|ios games?|手游|スマホゲーム|모바일 게임|мобильн/,
      "guides" => /\bmods?\b|guides?|walkthrough|tips|cheats|wiki|攻略|模组|공략|гайд/,
      "esports" => /esports|tournament|电竞|eスポーツ|e스포츠|киберспорт/,
      "pachinko" => /パチンコ|パチスロ|スロット|pachinko/
    },
    "travel" => {
      "hotels" => /hotels?|hostel|booking|accommodation|unterkunft|hébergement|酒店|民宿|ホテル|宿|호텔|отел|гостиниц/,
      "flights" => /flights?|airlines?|airport|airfare|机票|航空|航空券|항공|авиабилет|vuelos/,
      "transit" => /\bbus\b|transit|railway|\btrains?\b|metro|timetable|fahrplan|public transport|公交|铁路|地铁|電車|버스|автобус|поезд|электрич/,
      "maps" => /\bmaps?\b|navigation|route planner|地图|導航|地図|지도|карт/,
      "tourism" => /tourism|touris|museum|attraction|camping|vacation|holiday|turismo|景点|観光|관광|туризм/
    },
    "food" => {
      "recipes" => /recipes?|cooking|baking|rezept|recette|ricett|receita|receta|przepis|recept|συνταγ|công thức|resep|菜谱|食谱|レシピ|레시피|рецепт|кулинар/,
      "delivery" => /food delivery|order food|takeaway|delivery|外卖|出前|배달|доставка/,
      "restaurants" => /local business reviews|restaurants?|dining|cafe|reservations?|餐厅|美食|レストラン|グルメ|맛집|ресторан/,
      "drinks" => /wine|beer|coffee|\btea\b|cocktail|葡萄酒|咖啡|ワイン|커피|вино|кофе/
    },
    "auto" => {
      "makers" => /official (site|website)|models?\b|range|dealer|test drive|官网|車種|モデル|модел/,
      "marketplace" => /used cars|buy (a|your) car|sell (a|your) car|listings|二手车|中古車|중고차|с пробегом|coches de segunda|mobil bekas/,
      "parts" => /parts|repair|tyres?|tires|accessor|配件|部品|부품|запчаст|repuestos|ersatzteile/,
      "ev" => /electric vehicle|\bev\b|charging|tesla|电动|新能源|電気自動車|전기차|электромоб/,
      "moto" => /motorcycles?|motorbikes?|scooters?|摩托|バイク|오토바이|мотоцикл|\bmoto\b|xe máy/
    },
    "health" => {
      "medical" => /doctor|clinic|hospital|medical|symptoms?|disease|arzt|médecin|médico|医院|医疗|医療|病院|병원|врач|медицин/,
      "pharmacy" => /pharmacy|apotheke|pharmacie|farmacia|eczane|drugstore|药|薬局|약국|аптек/,
      "fitness" => /fitness|workout|\bgym\b|\bdiet|nutrition|yoga|running|健身|フィットネス|헬스|фитнес/,
      "mental" => /mental health|therapy|meditation|self-?care|mindfulness|autoconhecimento|心理|冥想|メンタル|명상|психолог|медитац/
    },
    "jobs" => {
      "listings" => /\bjobs?\b|vacanc|hiring|careers?|job (search|board|offers)|empleos?|emploi|stellenangebote|vagas|招聘|求职|求人|転職|채용|вакансии/,
      "freelance" => /freelanc|gigs?\b|side hustle|earn money|tasks? online|remote work|兼职|副業|부업|фриланс|заработ/,
      "hr" => /\bhr\b|payroll|human resources|benefits|recruiting software|人力资源|人事|인사|кадр/
    },
    "realestate" => {
      "buy" => /listings|brokerage|for sale|buy a (home|house)|homes for sale|vente|venta|verkauf|二手房|新房|買房|売買|매매|купить квартиру|продажа/,
      "rent" => /for rent|rental|\brent\b|location|alquiler|aluguel|miete|租房|賃貸|월세|전세|аренд/,
      "agents" => /agenc|agents?\b|realtor|broker|network of|中介|不動産会社|공인중개|агентств|imobiliária|inmobiliaria/
    },
    "gov" => {
      "services" => /government|ministry|official website|e-?government|portal|services?|gosuslugi|госуслуг|政务|手续|行政サービス|민원/,
      "law" => /legislat|parliament|court|police|polizei|justice|crime|法院|警察|議会|국회|суд|полиц/,
      "tax" => /\btax|social security|pension|税务|社保|年金|세금|налог|пенси/,
      "foreign" => /foreign affairs|state department|department of state|embassy|visa|外交|大使館|대사관|посольств/
    },
    "business" => {
      "saas" => /enterprise software|identity verification|virtual tours|\bsaas\b|platform for|software for|customer (support|service)|helpdesk|\bcrm\b|\berp\b|endpoint|企业服务|業務|솔루션|сервис для/,
      "marketing" => /polling|analytics company|advertising|marketing|\bad ?tech|programmatic|affiliate|\bseo\b|广告|营销|広告|광고|реклам|маркетинг|publicidad|werbung/,
      "logistics" => /parcels?|shipments?|\bcargo\b|package delivery|postal|parcel|tracking|logistics|freight|shipping|courier|delivery services|物流|快递|運送|배송|логистик|доставк|spedition/,
      "industry" => /solar|renewable|electricity|chip maker|printing|manufactur|industrial|factory|machinery|semiconductor|electronics|steel|energy|nuclear|agricultur|制造|工业|メーカー|제조|производ|завод/,
      "legal" => /law firm|lawyers?|attorneys?|legal|notary|法律|律师|弁護士|변호사|юрист|abogad|anwalt|avocat/
    }
  }.freeze

  GAMBLING = /välkomstbonus|เว็บตรง|ฝากถอน|เว็บพนัน|คาสิโน|บาคาร่า|สล็อต|বেটিং|sign-?up bonus|hiburan digital|🎰|ganhe até r\$|ক্যাসিনো|ক্যাসিনো|gali (bazar|disawar)|disawar|satta|matka(?!t)|kalyan ?(matka|chart|result|night|panel|jodi)|casino|\bslots?\b|slot gacor|gacor|togel|\bjudi\b|baccarat|jackpot|1xbet|\bbetting\b|sportsbook|lottery|lotto|bookmaker|roulette|próximo milionário|կազինո|խաղադրույք|apostas|bet365|\bmostbet|melbet|\b1win\b|dafabet|betway|sbobet|\bpkv\b|aviator game|\btoto\b|казино|ставки на спорт|букмекер|博彩|赌场|赌博|彩票|时时彩|娱乐城|腾龙娱乐|カジノ|토토|카지노|도박|바카라|슬롯|apuestas/
  # Gambling words that show up squashed into domain names (mawartoto, 1x-cricketwin, slot88).
  GAMBLING_DOMAIN = /toto(?=\d|-|\z)|mawartoto|olxtoto|togel|gacor|casino|kasino|judi(?!c)|slot(s|\d|gacor|online)|1xbet|\A1x-|1win|cricketwin|bet\d{2,}|\d{2,}bet|betting|sportsbook|baccarat|jackpot|satta|matka(?!t)|lottery|lotto|exchbet|\Avbet\z/
  # Placeholder and parked pages: not a real website yet.
  PLACEHOLDER = /for technical purposes|used strictly for technical|legitimate web address operated by|\Adomain information\z|has been informing visitors about topics such as|generated from cities\.json and templates|domain (is |may be )?for sale|what is this domain|buy this domain|this domain is (parked|for sale)|parked (free|domain)|domain parking|parking page|\Acoming soon\z|under construction|welcome to nginx|apache2? .*default page|\Ait works!?\z|test page for|\Aindex of \/|default web ?site page|account (has been )?suspended|\Afuture home of|website (is )?coming soon|\A(cpanel|plesk|webmail)\z|\Adomain (information|parked)\z|\Asuspended domain\z|\Aiis windows server\z|\A(domain )?default page\z|\Awelcome to (centos|ubuntu|fedora|openresty|litespeed)|\A\S+\.[a-z]{2,}(\.[a-z]{2})? is (now )?for sale|域名出售|该域名|ドメイン.*販売/

  # Words in the domain itself, tried when the homepage text matches nothing.
  DOMAIN_WORDS = [
    ["ecommerce", /shop|store|mall|market|deals|outlet/],
    ["media", /news|times|daily|post|tv\z|radio|anime|manga|movie|film|video|music/],
    ["games", /game/],
    ["finance", /bank|finance|invest|crypto|loan|pay\z/],
    ["travel", /travel|hotel|tour|trip|flight/],
    ["health", /health|clinic|pharma|med\z/],
    ["education", /learn|school|academy|study|edu/],
    ["dev", /dev|code|host|cloud|soft|tech/],
    ["jobs", /jobs|careers|hiring|vagas|empleo/],
    ["realestate", /realty|estate|homes\z|immo|imoveis|property/],
    ["auto", /auto|cars?\z|motors?\z|moto/],
    ["food", /recipe|food|cook|kitchen|eats\z/],
    ["books", /book|novel|read|lib\z/],
    ["business", /logistics|ads?\z|media\z/]
  ].freeze

  module_function

  def category(domain, text)
    DOMAIN_RULES.each { |cat, re| return cat if domain.match?(re) }
    t = text.to_s.downcase
    scores = WORDS.transform_values { |re| t.scan(re).size }
    biz = scores.delete("business")
    best, n = scores.max_by { |_, v| v }
    # "Business" words (company, marketing, enterprise) also show up on sites that belong
    # elsewhere, so business wins only when it clearly outweighs every other category.
    return "business" if biz.positive? && biz > 2 * n
    return best if n.positive?
    best, n = FALLBACK_WORDS.map { |cat, re| [cat, t.scan(re).size] }.max_by { |_, v| v }
    return best if n.positive?
    label = domain.to_s.downcase.split(".").first.to_s
    DOMAIN_WORDS.find { |_, re| label.match?(re) }&.first || "other"
  end

  def subcategory(category, text)
    rules = SUBCATEGORIES[category.to_s] or return nil
    t = text.to_s.downcase
    best, n = rules.map { |key, re| [key, t.scan(re).size] }.max_by { |_, v| v }
    best if n.positive?
  end

  def gambling?(domain, text) = "#{domain} #{text}".downcase.match?(GAMBLING) || (domain.split(".").first.to_s.downcase.match?(GAMBLING_DOMAIN) && !domain.match?(DOMAIN_RULES.assoc("gov")[1]))

  def placeholder?(title, description)
    [title, description].compact.any? { |s| s.strip.downcase.match?(PLACEHOLDER) }
  end
end
