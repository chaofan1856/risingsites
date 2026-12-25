module Admin
  module Api
    # Grok 连接: who may connect to /mcp, and the changes they sent.
    class AgentController < BaseController
      rescue_from(AgentChange::Invalid) { |e| render json: { error: e.message }, status: :unprocessable_content }

      def show
        render json: {
          url: mcp_url, direct: AgentChange.direct?, waiting: AgentChange.pending.newest.includes(:agent_key).map { |c| change_row(c) },
          done: AgentChange.where.not(status: "pending").newest.includes(:agent_key).limit(50).map { |c| change_row(c) },
          keys: AgentKey.connected.order(id: :desc).limit(50).map { |k| key_row(k) }
        }
      end

      def pending = render(json: { count: AgentChange.pending.count })

      # The consent page: who is asking, and where the answer goes.
      def request_info
        return unless ask
        host = URI.parse(@back).host
        render json: { name: @client.name, host: host, known: AgentClient.known_host?(host), direct: AgentChange.direct? }
      end

      def allow
        return unless ask
        code = AgentKey.allow!(name: @client.name, client_id: @client.id, redirect_uri: @back, challenge: params[:code_challenge])
        render json: { redirect: back_with(code: code) }
      end

      # The fixed key, shown this once.
      def create_key
        key, token = AgentKey.make_key!(params[:name])
        render json: key_row(key).merge(token: token), status: :created
      rescue ActiveRecord::RecordInvalid => e
        render_errors(e.record)
      end

      def revoke
        AgentKey.find(params[:id]).revoke!
        head :no_content
      end

      def approve
        change = AgentChange.find(params[:id])
        change.apply!(force: params[:force] == true)
        render json: change_row(change)
      rescue AgentChange::Outdated => e
        render json: { error: e.message, outdated: true }, status: :conflict
      end

      def undo
        change = AgentChange.find(params[:id])
        change.undo!(force: params[:force] == true)
        render json: change_row(change)
      rescue AgentChange::Outdated => e
        render json: { error: e.message, outdated: true }, status: :conflict
      end

      def reject
        change = AgentChange.find(params[:id])
        change.close!("rejected")
        render json: change_row(change)
      end

      private

      # Checks the assistant's request; renders why not and returns false when it can't be allowed.
      def ask
        @client = AgentClient.find(params[:client_id])
        @back = params[:redirect_uri].to_s
        problem = if @client.nil? || !@client.allows?(@back) then "这个连接请求无效，请回到 Grok 重新添加"
        elsif params[:response_type] != "code" || params[:code_challenge_method] != "S256" || !params[:code_challenge].to_s.match?(/\A[\w-]{43}\z/) then "这个连接请求缺少安全校验，不能允许"
        end
        render json: { error: problem }, status: :unprocessable_content if problem
        problem.nil?
      end

      def back_with(**answer)
        uri = URI.parse(@back)
        uri.query = [ uri.query, answer.merge(state: params[:state].presence, iss: request.base_url).compact.to_query ].compact_blank.join("&")
        uri.to_s
      end

      def key_row(k)
        { id: k.id, name: k.name, kind: k.kind, host: (URI.parse(k.redirect_uri).host if k.redirect_uri), connected_at: k.connected_at, last_used_at: k.last_used_at,
          expires_at: k.expires_at, state: k.revoked_at ? "revoked" : (k.expires_at.past? ? "expired" : "on") }
      end

      def change_row(c)
        gone = c.gone?
        { id: c.id, kind: c.kind, target: c.target, title: title(c), new_article: c.new_article?, by: c.agent_key.name, reason: c.reason, status: c.status, direct: c.direct, undoable: c.undoable?, created_at: c.created_at, decided_at: c.decided_at,
          gone: gone, outdated: !gone && c.outdated?, sends: (c.sends if c.pending?),
          fields: c.payload.sort_by { |k, _| AgentChange::ORDER.index(k) || 99 }.map { |k, v| { key: k, label: (AgentChange.setting_label(k) if c.kind == "settings"), before: c.before[k], after: v } } }
      end

      def title(c)
        case c.kind
        when "article" then c.payload["title"] || Article.where(id: c.target).pick(:title)
        when "settings" then "系统设置"
        when "update" then c.target == "monthly" ? "月度数据和月报（#{c.before["period"].to_s[0, 7]}）" : "周报（#{c.before["period"]}）"
        else c.target
        end
      end
    end
  end
end
