# RisingSites 飞网

每月更新的网站流量排行榜：收录 Tranco 前 100 万网站，也能实时查询任何域名。六种语言（中文默认，另有 en / ja / ko / ru / es）。

- 前台：Rails 8.1 服务端渲染（利于 SEO），样式沿用 Ant Design 的设计规范
- 后台：`/admin`，React 19 + Ant Design 5，代码在 `app/frontend/admin`
- 数据库：PostgreSQL
- 邮件：Resend（后台填写 API Key）
- 统计：Google Analytics 4，访客同意后才加载

## 本地开发

```bash
export PATH=$HOME/.rubies/3.4.13/bin:$PATH
bin/rails db:prepare
bin/rails server -p 3200
```

后台地址 http://localhost:3200/admin ，开发环境账号密码都是 `admin`。没有填 Resend API Key 时，邮件写进 `tmp/mails/`。

### 修改后台界面

改完 `app/frontend/admin` 里的文件后运行：

```bash
bin/build-admin
```

它直接调用 `node_modules` 里的 esbuild 程序，不需要安装 Node.js。打包结果 `app/assets/builds/admin.js` 提交到仓库，服务器上不需要 Node。`node_modules` 不进仓库，需要时从已有的机器复制一份。

### 自动测试

```bash
RAILS_ENV=test bin/rails db:create db:schema:load   # 第一次
bin/rails test
```

测试会用一组小的示例数据，检查以下内容：
- 6 种语言的所有页面
- CSV 下载
- 订阅、认领
- 后台接口、页面缓存、健康检查
- 6 种语言的文字是否一一对应

推送到 GitHub 后，`.github/workflows/ci.yml` 会自动跑安全扫描和全部测试，不需要设置任何密钥。

## 部署

- 用项目里的 `Dockerfile` 打包。容器启动时会自动执行数据库迁移。
- 把服务器上的一个目录挂到容器的 `/rails/storage`，里面放每月原始榜单和数据库备份，重新部署时不会丢。
- 后台的打包文件 `app/assets/builds/admin.js` 已提交到仓库，服务器上不需要 Node。改了后台界面，要先在本机运行 `bin/build-admin` 再提交。
- 页面缓存：
  - 首页、榜单、分类、国家、月报和说明页，会在服务器上整页缓存 15 分钟。
  - 后台保存任何内容、每月数据更新后，缓存会立即清空。
  - 这些页面和网站详情页都会带上 `Cache-Control: public, max-age=0, s-maxage=900` 头。浏览器每次都会重新确认（没变就返回很小的 304），前面加 Cloudflare 这类 CDN 可以缓存 15 分钟。**用了 CDN 的话，每次部署后要清一次 CDN 缓存**，否则它会继续给出旧版本的页面。
- 健康检查：`/up`。
  - 数据库和缓存都正常时返回 `ok`，否则返回 503。
  - `/up?detail=1` 会多告诉你数据月份是不是过期了。
  - 用 UptimeRobot 之类的免费服务每 5 分钟访问一次 `/up`，网站挂了会发提醒给你。

## 第一次上线：把本机数据搬到服务器

本机已经抓好了约 10 万个网站的首页、分好了类，直接搬过去，不用在服务器上重新抓。

1. 在本机导出（约 200 MB，不含本机的注册账号和邮件记录）：

   ```bash
   bin/export-for-launch
   ```

2. 把导出文件和每月原始榜单、封面图复制到服务器上挂载的 `storage/` 目录（`服务器` 换成你的服务器地址和目录）：

   ```bash
   rsync -av --progress storage/backups/launch-*.dump storage/tranco storage/covers 服务器:/path/to/storage/
   ```

3. 在服务器的容器里导入（数据库里已经有注册用户时会停下，不会覆盖正在运行的网站）：

   ```bash
   bin/import-launch-data storage/backups/launch-YYYYMMDD.dump
   ```

4. 打开 `/up?detail=1` 确认数据月份正确，再到后台看看网站数量。
5. 之后再用 `MISSING=1 bin/rails runner script/crawl_homepages.rb` 慢慢补抓剩下的网站。

## 服务器环境变量

| 变量 | 说明 |
| --- | --- |
| `DATABASE_URL` | PostgreSQL 连接地址 |
| `RAILS_MASTER_KEY` | `config/master.key` 的内容（后台保存的密钥靠它加密） |
| `ADMIN_EMAIL` / `ADMIN_PASSWORD` | 后台账号。不设置时生产环境后台无法登录；改密码后所有设备自动退出 |
| `APP_HOST` | 网站域名，用于邮件里的链接，默认 `risingsites.com` |
| `RESEND_API_KEY`、`MAIL_FROM`、`NOTIFY_EMAIL` | 可选。也可以在后台“系统设置 → 邮件”里填，后台填的优先 |
| `GA_MEASUREMENT_ID`、`GTM_ID` | 可选。也可以在后台“系统设置 → 访问统计”里填 |
| `TELEGRAM_BOT_TOKEN` | 可选。发到 Telegram 频道用的机器人 Token；也可以在后台“社交推送”里填 |
| `X_API_KEY`、`X_API_SECRET`、`X_ACCESS_TOKEN`、`X_ACCESS_SECRET` | 可选。发到 X 账号用的 4 个密钥（权限要 Read and write）；也可以在后台“社交推送”里填 |
| `BACKUP_REMOTE` | 可选。备份复制到哪里（rclone 远程名，如 `r2:risingsites-backups`），需要服务器上装好 rclone |
| `KEEP` / `REMOTE_KEEP_DAYS` | 可选。本机保留几份备份（默认 14）、远程保留几天（默认 60） |

## 定时任务

```cron
# 每月 2 日：下载新的 Tranco 榜单 → 导入 → 抓取首页 → 注册日期 → 重新分类 → 清缓存
0 6 2 * *  cd /app && RAILS_ENV=production bin/monthly >> log/monthly.log 2>&1
# 每天备份数据库：检查能否读回、复制到 BACKUP_REMOTE、本机保留 14 份、清理过期缓存文件
30 3 * * * cd /app && bin/backup >> log/backup.log 2>&1
```

- 某一步失败时，会给后台“系统设置 → 邮件 → 站长反馈通知”里的邮箱发提醒；网站运行中出错也会提醒（同一个错误 30 分钟内只发一次）。
- 月报邮件不会自动发出：数据更新完后，在后台“月报订阅”里先发一封测试给自己，再点“发送本月月报”。想自动发送就用 `SEND=1 bin/monthly`。
- `bin/monthly` 还会用新数据写一篇“本月涨得最快的网站”文章，6 种语言各一份**草稿**，不会自动发布：在后台“文章”里看过再发布。也可以在那里点“生成本月数据文章”。
- 增长榜、年度榜、新站榜、变现榜只收有像样名称、并且有简介或明确分类的网站。涨得快但信息不全的网站会进后台“网站数据 → 待核对”，可以按原因筛选，勾选后批量“可以上榜”或“隐藏”。
- 用户登录（`/login`，注册 `/signup`）：邮箱 + 自己设的密码（bcrypt 加密保存，至少 8 位），或 Google 登录；忘记密码可在 `/password/forgot` 收重置邮件（30 分钟有效），账号页可以修改密码。不登录也能看榜单第一页、最近 12 个月历史；登录后能翻完整榜单、看全部历史、下载 CSV。已登录的访客不走整页缓存。开启 Google 登录：在 Google Cloud 创建“Web 应用”OAuth 客户端，回调地址填 `https://你的域名/auth/google/callback`，把 ID 和密钥填到后台“系统设置 → 用户登录”（或环境变量 `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET`）。注册用户在后台“注册用户”里看。
- 年度榜比较本月和 12 个月前同月的估算访问量（`sites.growth_12m`，导入时算好）。
- 每月数据更新后，在后台“文章”页点“月报分享图”，给月报页画 6 种语言的分享图；点“生成本月数据文章”时也会一起画。
- `bin/monthly` 最后会预先算好分类、国家和月报的统计数，数据更新后第一个访客不用等。后台每次清缓存后也会在后台自动重算一遍。
- Telegram 频道和 X 账号的月报帖子也不会自动发：在后台“社交推送”里看过预览再点发布。想自动发布就用 `SOCIAL=1 bin/monthly`；同一个月每个渠道只会发一次，发帖记录在后台能看到。
- 文章在后台“文章”里写，每种语言一篇，同一篇文章的各语言版本用同一个网址名。正文里单独一行写 `{{site 域名}}` 会显示该网站的实时数据卡片。
- `storage/` 要放在部署之间保留的磁盘上：`storage/tranco/` 是每个月的原始榜单，导入时会用它们重建全部历史；`storage/backups/` 是数据库备份；`storage/covers/` 是在后台生成的文章封面图和月报分享图。设置了 `BACKUP_REMOTE`，备份会自动再复制一份到服务器以外的地方。备份失败也会发邮件提醒，就算数据库连不上也能发出，这时用的是环境变量里的 `NOTIFY_EMAIL` 和 `RESEND_API_KEY`。

## 常用脚本

| 命令 | 作用 |
| --- | --- |
| `bin/rails runner script/fetch_tranco.rb` | 下载最新榜单到 `storage/tranco/上个月.csv` |
| `FROM=2024-06 bin/rails runner script/fetch_tranco_history.rb` | 补下载过去的月份（已有的跳过），之后跑一次导入。现在本地有 2024-06 起 30 个月 |
| `bin/rails runner script/import_tranco.rb` | 导入所有月份的排名 |
| `bin/rails runner script/crawl_homepages.rb` | 抓取首页：名称、简介、语言、收款方式、是否成人或垃圾站 |
| `MISSING=1 bin/rails runner script/crawl_homepages.rb` | 只重抓没有简介或名称不像样的网站（上线后跑一次） |
| `bin/rails runner script/registration_dates.rb` | 查询域名注册日期（新站榜要用） |
| `bin/rails runner script/reclassify.rb` | 按规则重新分类，并隐藏域名停放页、服务器默认页这类空壳网站（人工核对过和站长认领的网站不动）。规则更新后上线时跑一次 |
| `bin/rails runner script/send_monthly.rb` | 发送月报（`DRY_RUN=1` 只统计，`ONLY=邮箱` 只发一个） |
| `bin/rails runner script/post_social.rb` | 把本月月报发到 Telegram 频道和 X 账号（`DRY_RUN=1` 只显示帖子内容） |
