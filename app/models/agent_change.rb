# A change an assistant suggested through /mcp. Nothing happens until the owner agrees in the
# console. `before` holds the same fields as they were, so a later edit by hand isn't lost unseen.
class AgentChange < ApplicationRecord
  class Invalid < StandardError; end
  class Outdated < StandardError; end

  MAX_PENDING = 200
  ORDER = %w[title name locale slug summary description category country body publish hidden noindex].freeze # as shown to the owner

  # What an assistant may suggest in 系统设置. Left out on purpose: every key and password, payments
  # and prices of the plan, mail, sign-in, analytics tags and search-console codes.
  SETTINGS = {
    "site.notice" => "页面顶部提示条", "site.x" => "X 账号", "site.telegram" => "Telegram 账号",
    "seo.indexing" => "允许搜索引擎收录", "seo.titles" => "首页 SEO 标题", "seo.descriptions" => "首页 SEO 描述", "seo.og_image" => "分享图",
    "social.locale" => "发帖语言",
    "updates.monthly_on" => "每月自动更新", "updates.monthly_day" => "每月更新日期", "updates.monthly_publish" => "自动发布月报文章",
    "updates.monthly_email" => "自动给订阅用户发月报邮件", "updates.monthly_social" => "月报自动发到 Telegram 和 X",
    "updates.weekly_on" => "每周自动更新", "updates.weekly_day" => "每周更新日期（1 是周一）", "updates.weekly_social" => "周报自动发到 Telegram 和 X",
    "updates.lists_on" => "每周保存免费榜单", "ads.currency" => "广告价格币种"
  }.merge(AdSlot::FORMATS.keys.to_h { |s| [ "ads.price_#{s}", "广告月价" ] }).freeze

  belongs_to :agent_key
  scope :pending, -> { where(status: "pending") }
  scope :newest, -> { order(id: :desc) }

  def self.setting_label(key)
    slot = key[/\Aads\.price_(.+)/, 1]
    slot ? "#{SETTINGS[key]}（#{I18n.t("adv.slots.#{slot}.t", locale: :zh)}）" : SETTINGS[key]
  end

  # What an update run also sends or publishes by itself, as switched on now (for the owner to see).
  def sends
    return [] unless kind == "update"
    %w[publish email social].map { |n| "updates.#{target}_#{n}" }.select { |k| SETTINGS.key?(k) && Setting.get(k) }.map { |k| SETTINGS[k] }
  end

  # Checks a suggestion the way the console would, and stores it.
  def self.suggest!(key, kind:, target: nil, payload:, reason: nil)
    change = new(agent_key: key, kind: kind, target: target&.to_s, payload: payload.as_json, reason: reason.to_s.strip.first(500).presence)
    change.prepare!
    key.with_lock do
      raise Invalid, "Too many changes are waiting. The owner has to go through them first." if pending.count >= MAX_PENDING
      change.save!
    end
    change
  end

  def prepare!
    if kind == "settings"
      payload.each { |k, v| payload[k] = Setting.get(k).to_h.merge(v) if v.is_a?(Hash) } # languages not mentioned stay
    end
    self.before = current
    self.payload = payload.reject { |k, v| before.key?(k) && before[k] == v } unless new_article?
    raise Invalid, "Nothing would change: these values are already in place." if payload.empty?
    check!
    if new_article? && AgentChange.pending.where(kind: "article", target: nil).any? { |c| c.payload.values_at("locale", "slug") == payload.values_at("locale", "slug") }
      raise Invalid, "A new article with this language and slug is already waiting. Withdraw it first."
    end
    raise Invalid, "This update is already waiting for the owner." if kind == "update" && AgentChange.pending.exists?(kind: kind, target: target)
  end

  def new_article? = kind == "article" && target.nil?
  def pending? = status == "pending"

  # The fields this change touches, as they are now.
  def current
    case kind
    when "article" then new_article? ? {} : record.attributes.merge("publish" => record.published_at.present?).slice(*payload.keys)
    when "settings" then payload.keys.to_h { |k| [ k, Setting.get(k) ] }
    # Out of date once a new issue is due, or the same one was made in the meantime.
    when "update" then { period: AutoUpdate.period(target), last_run: UpdateRun.where(kind: target, status: "done").maximum(:id) }
    else record.attributes.slice(*payload.keys)
    end.as_json
  end

  def outdated? = pending? && before != current
  def gone? = pending? && record_missing?

  def apply!(force: false)
    with_lock do
      raise Invalid, "这条修改已经处理过了" unless pending?
      raise Invalid, "找不到要修改的内容，可能已经删除" if record_missing?
      raise Outdated, "提交之后这里又改过" if outdated? && !force
      check!
      write!
      update!(status: "applied", decided_at: Time.current)
    end
    StatsCache.drop_pages
  end

  def close!(status)
    with_lock do
      raise Invalid, "这条修改已经处理过了" unless pending?
      update!(status: status, decided_at: Time.current)
    end
  end

  private

  def record
    @record ||= case kind
    when "article" then target ? Article.find(target) : Article.new
    when "site" then Site.find_by!(domain: target)
    when "seo_page" then SeoPage.find_or_initialize_by(path: target)
    end
  end

  def record_missing?
    record
    false
  rescue ActiveRecord::RecordNotFound
    true
  end

  def check!
    error = case kind
    when "settings" then SettingsCheck.error(payload)
    when "site" then SiteEdit.clean(payload).last
    when "update" then "这个更新已经在运行或排队了" if UpdateRun.open.exists?(kind: target)
    else
      assign
      record.errors.map(&:message).uniq.join("；") unless record.valid?
    end
    raise Invalid, error if error.present?
  end

  def assign
    record.assign_attributes(payload.except("publish"))
    return unless kind == "article" && payload.key?("publish")
    record.published_at = payload["publish"] ? record.published_at || Time.current : nil
  end

  def write!
    case kind
    when "settings" then Setting.update_all_from(payload)
    when "site" then SiteEdit.apply!(record, SiteEdit.clean(payload).first)
    when "update" then AutoUpdate.request!(target)
    else
      assign
      record.save!
    end
  end
end
