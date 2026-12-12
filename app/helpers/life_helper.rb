module LifeHelper
  TRAIT_LABELS = { c: "勤勉性", e: "外向性", a: "協調性", o: "開放性", n: "心配性" }.freeze

  # 金額を「2億2,408万円」の形にする
  def yen(v)
    v = v.to_f
    sign = v.negative? ? "−" : ""
    man = (v.abs / 10_000).round
    oku, rest = man.divmod(10_000)
    body = if oku.positive?
             rest.zero? ? "#{oku}億" : "#{oku}億#{number_with_delimiter(rest)}万"
           else
             "#{number_with_delimiter(rest)}万"
           end
    "#{sign}#{body}円"
  end

  def signed_yen(v) = (v.to_f.negative? ? "" : "+") + yen(v)
  def signed(v, unit = "") = "#{v.to_f.negative? ? '' : '+'}#{v}#{unit}"
  def pct(v) = "#{(v.to_f * 100).round(1)}%"

  # 業種と性格の相性の言葉
  def fit_label(v)
    v = v.to_f
    return "とても合う" if v >= 0.5
    return "合う" if v >= 0.15
    return "ふつう" if v > -0.15
    "あまり合わない"
  end

  # 途中から始めた人は「これからの」生涯年収
  def income_label(r)
    r[:start_age].to_i > 22 || %w[employee nonregular self retired homemaker].include?(r[:status].to_s) ? "これからの生涯年収" : "生涯年収"
  end

  # 総合ランク（幸福度と生涯年収の中央値から）
  # 途中の年齢から始めた人は、残りの働く年数に合わせて基準の生涯年収を小さくする
  # 収入がない人（年金生活・専業主婦など）は幸福度だけで決める
  def life_rank(stats, start_age = 17)
    base = 250_000_000.0 * ((65 - start_age.to_i) / 45.0).clamp(0.05, 1.0)
    income = stats[:income][:p50].to_f
    score = stats[:happiness][:p50].to_f + (income.positive? ? Math.log2([income, 1].max / base) * 6 : 0)
    case score
    when 78.. then "S"
    when 70...78 then "A"
    when 62...70 then "B"
    when 54...62 then "C"
    when 46...54 then "D"
    else "E"
    end
  end

  # 転生ガチャのレア度
  def rarity(life, stats)
    v = life[:lifetime_income].to_f
    return "SSR" if v >= stats[:income][:p90] && life[:happiness].to_f >= stats[:happiness][:p50]
    return "SR" if v >= stats[:income][:p50]
    return "R" if v >= stats[:income][:p10]
    "N"
  end

  # ヒストグラム（あなたの人生の位置に線を引く）
  def histogram_svg(hist, marker: nil, label_fmt: ->(x) { x.round.to_s }, color: "#f2c14e")
    w = 560
    h = 160
    pad = 24
    counts = hist[:counts]
    max = [counts.max.to_f, 1].max
    bw = (w - pad * 2).to_f / counts.size
    lo = hist[:lo].to_f
    hi = hist[:hi].to_f
    bars = counts.each_with_index.map do |c, i|
      bh = (h - pad * 2) * c / max
      x = pad + i * bw
      %(<rect x="#{x.round(1)}" y="#{(h - pad - bh).round(1)}" width="#{(bw - 2).round(1)}" height="#{bh.round(1)}" rx="2" fill="#{color}" opacity="0.85"/>)
    end.join
    ticks = [0, 0.25, 0.5, 0.75, 1].map do |t|
      x = pad + t * (w - pad * 2)
      %(<text x="#{x.round}" y="#{h - 6}" font-size="11" fill="#9aa3b5" text-anchor="middle">#{ERB::Util.h(label_fmt.call(lo + t * (hi - lo)))}</text>)
    end.join
    mark = ""
    if marker
      mx = pad + ((marker.to_f - lo) / (hi - lo)).clamp(0, 1) * (w - pad * 2)
      mark = %(<line x1="#{mx.round(1)}" x2="#{mx.round(1)}" y1="#{pad - 8}" y2="#{h - pad}" stroke="#ff6b6b" stroke-width="2" stroke-dasharray="4 3"/>) +
             %(<text x="#{mx.round(1)}" y="#{pad - 10}" font-size="11" fill="#ff6b6b" text-anchor="middle">この人生</text>)
    end
    raw(%(<svg viewBox="0 0 #{w} #{h}" class="chart" role="img">#{bars}#{ticks}#{mark}</svg>))
  end

  # 年齢ごとの折れ線グラフ
  def line_svg(series, key, color:, fmt:, zero_line: false, fixed_max: nil, fixed_min: nil)
    return "" if series.blank?
    w = 560
    h = 180
    pl = 64
    pr = 12
    pt = 14
    pb = 26
    xs = series.map { |s| s[:age].to_f }
    ys = series.map { |s| s[key].to_f }
    xmin, xmax = xs.min, [xs.max, xs.min + 1].max
    ymin = fixed_min || [ys.min, 0].min
    ymax = fixed_max || [ys.max, ymin + 1].max
    sx = ->(x) { pl + (x - xmin) / (xmax - xmin) * (w - pl - pr) }
    sy = ->(y) { pt + (1 - (y - ymin) / (ymax - ymin)) * (h - pt - pb) }
    pts = series.map { |s| "#{sx.(s[:age].to_f).round(1)},#{sy.(s[key].to_f).round(1)}" }.join(" ")
    grid = [0, 0.5, 1].map do |t|
      y = ymin + t * (ymax - ymin)
      %(<line x1="#{pl}" x2="#{w - pr}" y1="#{sy.(y).round(1)}" y2="#{sy.(y).round(1)}" stroke="#2a3245"/>) +
        %(<text x="#{pl - 6}" y="#{(sy.(y) + 4).round(1)}" font-size="10" fill="#9aa3b5" text-anchor="end">#{ERB::Util.h(fmt.call(y))}</text>)
    end.join
    zero = zero_line && ymin.negative? ? %(<line x1="#{pl}" x2="#{w - pr}" y1="#{sy.(0).round(1)}" y2="#{sy.(0).round(1)}" stroke="#ff6b6b" stroke-dasharray="3 3"/>) : ""
    ages = [xmin, (xmin + xmax) / 2, xmax].map do |a|
      %(<text x="#{sx.(a).round(1)}" y="#{h - 6}" font-size="11" fill="#9aa3b5" text-anchor="middle">#{a.round}歳</text>)
    end.join
    raw(%(<svg viewBox="0 0 #{w} #{h}" class="chart" role="img">#{grid}#{zero}<polyline points="#{pts}" fill="none" stroke="#{color}" stroke-width="2.2" stroke-linejoin="round"/>#{ages}</svg>))
  end

  # 性格のレーダーチャート（-2〜+2）
  def radar_svg(traits)
    size = 260
    c = size / 2.0
    r = 90.0
    keys = %i[c e a o n]
    angle = ->(i) { -Math::PI / 2 + i * 2 * Math::PI / keys.size }
    pt = ->(i, v) { [c + Math.cos(angle.(i)) * r * v, c + Math.sin(angle.(i)) * r * v] }
    rings = [0.25, 0.5, 0.75, 1].map do |t|
      %(<polygon points="#{keys.each_index.map { |i| pt.(i, t).map { |x| x.round(1) }.join(',') }.join(' ')}" fill="none" stroke="#2a3245"/>)
    end.join
    vals = keys.map { |k| ((traits[k].to_f + 2) / 4).clamp(0.05, 1) }
    shape = %(<polygon points="#{vals.each_with_index.map { |v, i| pt.(i, v).map { |x| x.round(1) }.join(',') }.join(' ')}" fill="#f2c14e55" stroke="#f2c14e" stroke-width="2"/>)
    labels = keys.each_with_index.map do |k, i|
      x, y = pt.(i, 1.22)
      %(<text x="#{x.round(1)}" y="#{(y + 4).round(1)}" font-size="12" fill="#e6e9f0" text-anchor="middle">#{TRAIT_LABELS[k]}</text>)
    end.join
    raw(%(<svg viewBox="0 0 #{size} #{size}" class="radar" role="img">#{rings}#{shape}#{labels}</svg>))
  end

  def event_icon(kind)
    { "start" => "▶", "work" => "💼", "good" => "↑", "lucky" => "★", "bad" => "↓", "info" => "・", "end" => "■" }[kind.to_s] || "・"
  end
end
