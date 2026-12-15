# Previews at /rails/mailers (development only). ?locale=en etc. picks the language.
class SubscriptionMailerPreview < ActionMailer::Preview
  def confirm = SubscriptionMailer.confirm(sample)
  def monthly = SubscriptionMailer.monthly(sample, MonthlyReport.find(DataMonth.current.strftime("%Y-%m")))

  private

  def sample = Subscriber.new(id: 0, email: "reader@example.com", locale: params[:locale].presence_in(%w[zh en ja ko ru es]) || "zh", created_at: Time.current)
end
