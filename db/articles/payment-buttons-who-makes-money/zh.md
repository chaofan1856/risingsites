---
title: 看支付按钮就知道谁在赚钱：变现榜前 50 名的规律
summary: RisingSites 会检查每个网站接入了哪家支付服务。翻完变现榜前 50 名：一半用 Stripe，做电商的偏爱 Klarna，做开发者工具的小团队常用 Paddle，WordPress 主题站悄悄赚得不少。
---
一个网站赚不赚钱，外人很难知道。但有一个线索藏不住：**它接了哪家的支付**。RisingSites 会读取每个网站的公开首页，看它加载了哪家支付服务的代码（Stripe、PayPal、Paddle、Klarna 等），有接入的就会进[变现榜](/monetized)。

下面是 2026 年 11 月变现榜前 50 名里能看出的规律。

## 前三名：一个文档库、一个图标库、一个 AI 模型库

{{site scribd.com}}

{{site fontawesome.com}}

{{site huggingface.co}}

- **scribd.com**：文档和电子书订阅，估算月访问约 8,590 万。
- **fontawesome.com**：图标库，免费版人人在用，专业版收费，约 6,250 万访问。
- **huggingface.co**：AI 模型和数据集社区，约 4,150 万访问。

三个都是 Stripe，三个都是**订阅制**，而且三个都有大量免费用户。先用免费吸引人，再把一小部分人转成付费用户，这是变现榜上最常见的模式。

## 一半的网站用 Stripe

前 50 名里，支付服务的分布大概是这样（一个网站可能接了好几家）：

- **Stripe：25 个**，正好一半。新闻媒体（mirror.co.uk、express.co.uk）、开发者工具（porkbun.com、wireshark.org）、AI（grok.com）都在用。
- **PayPal：8 个**，**Klarna：8 个**。Klarna 是"先买后付"，基本都是电商和票务：ticketmaster.com、michaelkors.com、jysk.de。
- **Braintree：5 个**，**Razorpay：4 个**（印度市场，如 deccanherald.com）。
- **Paddle：3 个**，**Chargebee：3 个**，**Adyen：2 个**（starlink.com、bose.com）。

## 小团队的信号：Paddle 和 WordPress 主题

大公司用什么支付并不稀奇，更有参考价值的是那些**小团队**：

- **Paddle** 会帮卖家处理全球税务，很受独立开发者欢迎。榜上用 Paddle 的三个都是小而美的工具：freeipapi.com（IP 查询 API，约 600 万访问）、temp-mail.org（临时邮箱，约 580 万）、bootstrapmade.com（Bootstrap 模板，约 320 万）。
- **WordPress 主题和插件**是一个被低估的生意。前 50 名里有 5 个：wpastra.com（1,920 万访问）、athemes.com、qodeinteractive.com、catchthemes.com、famethemes.com。
- **heyzine.com**：把 PDF 变成翻页电子书，介绍里写着"免费、无广告、无水印"，估算月访问约 1,100 万，用 Stripe 收高级版的钱。

## 想做一个能赚钱的网站？

1. **免费版要真的好用。** 榜上的订阅类工具（Scribd、Font Awesome、Hugging Face、heyzine）都有一个能独立使用的免费版本，付费是锦上添花。
2. **卖给开发者和设计师，付费意愿更高。** 图标、模板、主题、API，都是"花点钱能省很多时间"的东西。
3. **一开始就接好支付。** 在 Stripe 或 Paddle 注册一个账号只要一个下午。有了支付按钮，才会知道用户愿不愿意掏钱。

## 数据说明

支付服务是从网站首页公开加载的脚本里识别出来的。只在其他页面或 App 里付费的网站不会被统计到，所以实际在赚钱的网站比榜上更多。访问量是根据公开排名估算的，可能相差几倍。详见[数据说明](/methodology)。
