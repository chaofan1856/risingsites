# Turns a web rank into an estimated number of monthly visits by
# interpolating between calibration anchors on a log-log scale.
# Every number it returns is an estimate and is labelled as one.
module TrafficEstimate
  ANCHORS = [
    [1, 80_000_000_000],
    [10, 4_000_000_000],
    [100, 500_000_000],
    [1_000, 40_000_000],
    [10_000, 3_000_000],
    [100_000, 150_000],
    [1_000_000, 6_000]
  ].freeze

  def self.visits(rank)
    return if rank.nil? || rank < 1
    lo, hi = ANCHORS.each_cons(2).find { |(r1, _), (r2, _)| rank >= r1 && rank <= r2 } || ANCHORS.last(2)
    x1, y1 = Math.log10(lo[0]), Math.log10(lo[1])
    x2, y2 = Math.log10(hi[0]), Math.log10(hi[1])
    t = (Math.log10(rank) - x1) / (x2 - x1)
    (10**(y1 + t * (y2 - y1))).round
  end
end
