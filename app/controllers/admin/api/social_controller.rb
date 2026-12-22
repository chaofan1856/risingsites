module Admin
  module Api
    # 社交推送: the monthly post on the site's Telegram channel and X account.
    class SocialController < BaseController
      NET_ERRORS = [ TelegramClient::Error, XClient::Error, Net::OpenTimeout, Net::ReadTimeout, SocketError, OpenSSL::SSL::SSLError, Errno::ECONNREFUSED ].freeze

      def show
        posts = SocialPost.order(created_at: :desc).limit(30).map { |p| p.slice(:id, :channel, :kind, :month, :locale, :status, :url, :error, :body, :created_at) }
        data = { telegram: { ready: MonthlySocial.ready?(:telegram), chat: MonthlySocial.telegram_chat }, x: { ready: MonthlySocial.ready?(:x) }, posts: posts }
        begin
          social = MonthlySocial.new
          data.merge!(month: social.report.to_param, locale: social.locale,
                      previews: { telegram: social.telegram_text, x: social.x_text },
                      x_length: MonthlySocial.x_length(social.x_text), x_limit: MonthlySocial::X_LIMIT,
                      posted: SocialPost::CHANNELS.index_with { |c| social.posted?(c) })
        rescue MonthlySocial::Error => e
          data[:error] = e.message
        end
        render json: data
      end

      # Checks the keys without posting anything.
      def check
        result = case params[:channel]
                 when "telegram"
                   chat = MonthlySocial.telegram_chat or raise TelegramClient::Error, "还没有填写频道"
                   TelegramClient.new.check(chat)
                 when "x" then XClient.new.me.slice("username", "name")
                 else return head(:not_found)
                 end
        render json: result
      rescue *NET_ERRORS => e
        render json: { error: e.message }, status: :unprocessable_content
      end

      def create
        post = MonthlySocial.new.post(params[:channel], again: ActiveModel::Type::Boolean.new.cast(params[:again]))
        return render(json: { error: post.error }, status: :unprocessable_content) if post.status == "failed"
        render json: post.slice(:id, :status, :url)
      rescue MonthlySocial::Error => e
        render json: { error: e.message }, status: :unprocessable_content
      end
    end
  end
end
