# A site a member wants to hear about. last_change_id: the newest change already emailed.
class Watch < ApplicationRecord
  belongs_to :user
  belongs_to :site

  before_create { self.last_change_id = SiteChange.where(site_id: site_id).maximum(:id).to_i }
  after_destroy { [ SiteCheck, SiteScan ].each { |c| c.where(site_id: site_id).delete_all } unless Watch.exists?(site_id: site_id) }
end
