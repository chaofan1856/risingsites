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

## 服务器环境变量

| 变量 | 说明 |
| --- | --- |
| `DATABASE_URL` | PostgreSQL 连接地址 |
| `RAILS_MASTER_KEY` | `config/master.key` 的内容（后台保存的密钥靠它加密） |
| `ADMIN_EMAIL` / `ADMIN_PASSWORD` | 后台账号。不设置时生产环境后台无法登录；改密码后所有设备自动退出 |
| `APP_HOST` | 网站域名，用于邮件里的链接，默认 `risingsites.com` |
| `RESEND_API_KEY`、`MAIL_FROM`、`NOTIFY_EMAIL` | 可选。也可以在后台“系统设置 → 邮件”里填，后台填的优先 |
| `GA_MEASUREMENT_ID`、`GTM_ID` | 可选。也可以在后台“系统设置 → 访问统计”里填 |

## 定时任务

```cron
# 每月 2 日：下载新的 Tranco 榜单 → 导入 → 抓取首页 → 注册日期 → 重新分类 → 清缓存
0 6 2 * *  cd /app && RAILS_ENV=production bin/monthly >> log/monthly.log 2>&1
# 每天备份数据库，保留最近 14 份
30 3 * * * cd /app && bin/backup >> log/backup.log 2>&1
```

- 某一步失败时，会给后台“系统设置 → 邮件 → 站长反馈通知”里的邮箱发提醒；网站运行中出错也会提醒（同一个错误 30 分钟内只发一次）。
- 月报邮件不会自动发出：数据更新完后，在后台“月报订阅”里先发一封测试给自己，再点“发送本月月报”。想自动发送就用 `SEND=1 bin/monthly`。
- `storage/` 要放在部署之间保留的磁盘上：`storage/tranco/` 是每个月的原始榜单，导入时会用它们重建全部历史；`storage/backups/` 是数据库备份。备份最好再复制一份到服务器以外的地方。

## 常用脚本

| 命令 | 作用 |
| --- | --- |
| `bin/rails runner script/fetch_tranco.rb` | 下载最新榜单到 `storage/tranco/上个月.csv` |
| `bin/rails runner script/import_tranco.rb` | 导入所有月份的排名 |
| `bin/rails runner script/crawl_homepages.rb` | 抓取首页：名称、简介、语言、收款方式、是否成人或垃圾站 |
| `bin/rails runner script/registration_dates.rb` | 查询域名注册日期（新站榜要用） |
| `bin/rails runner script/reclassify.rb` | 按规则重新分类（人工核对过和站长认领的网站不动） |
| `bin/rails runner script/send_monthly.rb` | 发送月报（`DRY_RUN=1` 只统计，`ONLY=邮箱` 只发一个） |
