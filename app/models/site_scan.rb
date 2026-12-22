class SiteScan < ApplicationRecord
  belongs_to :site
  LIGHT = %w[id site_id map_pages maps_at report scanned_at].freeze # without the long list of known addresses
end
