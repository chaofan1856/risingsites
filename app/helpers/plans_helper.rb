# Wording of the plan that depends on which ways to pay are set up.
module PlansHelper
  def plan_terms = (Billing.configured? ? t("member.terms_items") : t("member.terms_items").drop(2)) + (CryptoBilling.configured? ? t("member.crypto.terms") : [])
  def plan_privacy = (Billing.configured? ? t("member.privacy_items") : []) + (CryptoBilling.configured? ? t("member.crypto.privacy") : [])

  def plan_faq
    faq = t("member.faq")
    faq = faq.drop(1) unless Billing.configured? || !Billing.ready?
    CryptoBilling.ready? ? faq + [ { q: t("member.crypto.faq_q"), a: t("member.crypto.faq_a") } ] : faq
  end
end
