# Server-rendered SVG charts, so pages need no chart library.
module ChartHelper
  SERIES_COLORS = %w[#1677ff #fa8c16 #13a8a8 #722ed1 #eb2f96].freeze

  def sparkline(values, width: 120, height: 32)
    values = values.compact
    return "" if values.size < 2
    min, max = values.minmax
    span = (max - min).nonzero? || 1
    step = width.to_f / (values.size - 1)
    pts = values.each_with_index.map { |v, i| [(i * step).round(1), (height - 3 - (v - min) / span.to_f * (height - 6)).round(1)] }
    up = values.last >= values.first
    line = pts.map { |x, y| "#{x},#{y}" }.join(" ")
    area = "0,#{height} #{line} #{width},#{height}"
    tag.svg(class: "spark #{up ? 'up' : 'down'}", viewBox: "0 0 #{width} #{height}", width: width, height: height, preserveAspectRatio: "none", aria: { hidden: true }) do
      safe_join([tag.polygon(points: area, class: "area"), tag.polyline(points: line, class: "line")])
    end
  end

  # series: [{ label:, points: [[Date, value], ...] }]
  def line_chart(series, log: false, invert: false, fmt: nil, height: 300, width: 1000)
    series = series.reject { |s| s[:points].blank? }
    return "" if series.empty?
    fmt ||= ->(v) { compact_number(v.round) }
    pad_l, pad_r, pad_t, pad_b = 64, 16, 16, 30
    months = series.flat_map { |s| s[:points].map(&:first) }.uniq.sort
    values = series.flat_map { |s| s[:points].map(&:last) }.compact
    f = log ? ->(v) { Math.log10([v, 1].max) } : ->(v) { v.to_f }
    lo, hi = values.map(&f).minmax
    if log
      lo, hi = lo.floor, hi.ceil
      hi += 1 if hi == lo
      ticks = (lo..hi).map { |e| 10**e }
      if hi - lo <= 2
        ticks = (lo...hi).flat_map { |e| [1, 2, 5].map { |m| m * 10**e } } + [10**hi]
      end
    else
      lo = 0
      step = nice_step(hi / 4.0)
      hi = (hi / step).ceil * step
      hi = step if hi.zero?
      ticks = (0..(hi / step).round).map { |i| i * step }
    end
    plot_w, plot_h = width - pad_l - pad_r, height - pad_t - pad_b
    x_of = ->(m) { pad_l + (months.size == 1 ? plot_w / 2.0 : months.index(m) * plot_w.to_f / (months.size - 1)) }
    y_of = lambda do |v|
      frac = (f.(v) - lo) / (hi - lo).to_f
      invert ? pad_t + frac * plot_h : pad_t + plot_h - frac * plot_h
    end

    parts = []
    ticks.each do |tv|
      y = y_of.(tv).round(1)
      parts << tag.line(x1: pad_l, x2: width - pad_r, y1: y, y2: y, class: "grid")
      parts << tag.text(fmt.(tv), x: pad_l - 8, y: y + 4, class: "tick", "text-anchor": "end")
    end
    label_every = (months.size / 6.0).ceil
    months.each_with_index do |m, i|
      next unless (months.size - 1 - i) % label_every == 0
      parts << tag.text(month_label(m, short: true), x: x_of.(m).round(1), y: height - 8, class: "tick", "text-anchor": "middle")
    end
    series.each_with_index do |s, i|
      color = s[:color] || SERIES_COLORS[i % SERIES_COLORS.size]
      pts = s[:points].map { |m, v| "#{x_of.(m).round(1)},#{y_of.(v).round(1)}" }
      if series.size == 1 && !log && !invert
        base = pad_t + plot_h
        area = "#{x_of.(s[:points].first[0]).round(1)},#{base} #{pts.join(' ')} #{x_of.(s[:points].last[0]).round(1)},#{base}"
        parts << tag.polygon(points: area, fill: color, class: "area")
      end
      parts << tag.polyline(points: pts.join(" "), stroke: color, class: "series")
      s[:points].each do |m, v|
        parts << tag.circle(cx: x_of.(m).round(1), cy: y_of.(v).round(1), r: 3.5, fill: color, class: "dot") do
          tag.title("#{s[:label]} · #{month_label(m)} · #{fmt.(v)}")
        end
      end
    end
    tag.svg(safe_join(parts), class: "chart", viewBox: "0 0 #{width} #{height}", role: "img", aria: { label: series.map { |s| s[:label] }.join(", ") })
  end

  private

  def nice_step(raw)
    return 1 if raw <= 0
    mag = 10**Math.log10(raw).floor
    [1, 2, 2.5, 5, 10].map { |m| m * mag }.find { |s| s >= raw }
  end
end

module ChartHelper
  def site_cell(site, col)
    case col
    when :growth then tag.td(growth_badge(site.growth_3m), class: "num")
    when :web_rank then tag.td("##{number_with_delimiter(site.latest_rank)}", class: "num")
    when :age then tag.td(age_label(site.age_months), class: "num")
    when :payments then tag.td(safe_join(site.payment_providers.map { |p| tag.span(p, class: "pay") }), class: "hide-sm")
    when :trend then tag.td(sparkline(site.monthly_ranks.map(&:visits)), class: "hide-sm")
    end
  end
end
