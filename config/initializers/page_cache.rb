# Part of every PageCache key, so a deploy never serves pages rendered by the old code
# (which would point at old asset file names). Set once at boot, before Puma forks workers.
Rails.application.config.x.code_stamp = ENV["GIT_REVISION"].presence || Time.now.to_i.to_s
