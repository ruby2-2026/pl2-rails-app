# モンテカルロ・シミュレーション（同じ回答で何千回も人生をやり直す）と集計
module LifeSim
  class Analyzer
    RUNS = 3000
    FACTOR_RUNS = 400

    def initialize(answers, seed)
      @profile = Profile.new(answers)
      @answers = @profile.answers
      @seed = seed.to_i
      @sim = Simulator.new(@profile)
    end

    attr_reader :profile

    def life_seed(i) = @seed * 100_003 + i

    def run_all(n = RUNS, sim = @sim)
      Array.new(n) { |i| sim.run(life_seed(i)) }
    end

    def self.pct(sorted, q)
      return 0 if sorted.empty?
      idx = ((sorted.size - 1) * q).round
      sorted[idx]
    end

    def summarize(lives)
      inc = lives.map { |l| l[:lifetime_income] }.sort
      ast = lives.map { |l| l[:assets_at_death] }.sort
      age = lives.map { |l| l[:death_age] }.sort
      hap = lives.map { |l| l[:happiness] }.sort
      pc = ->(arr) { { p10: self.class.pct(arr, 0.1), p50: self.class.pct(arr, 0.5), p90: self.class.pct(arr, 0.9) } }
      n = lives.size.to_f
      {
        income: pc.(inc), assets: pc.(ast), death_age: pc.(age), happiness: pc.(hap),
        mean: { income: inc.sum / n, assets: ast.sum / n, age: age.sum / n, happiness: hap.sum / n },
        prob: {
          over_10m: (lives.count { |l| l[:ever_10m] } / n),
          over_300m: (lives.count { |l| l[:lifetime_income] >= 300_000_000 } / n),
          accident: (lives.count { |l| l[:cause] == :accident } / n),
          before_65: (lives.count { |l| l[:death_age] < 65 } / n),
          over_90: (lives.count { |l| l[:death_age] >= 90 } / n),
          bankrupt: (lives.count { |l| l[:bankrupt] } / n),
          smoker: (lives.count { |l| l[:smoker] } / n),
          partner: (lives.count { |l| l[:partner] } / n),
          startup_success: lives.count { |l| l[:startup] == true } / n,
          landed: lives.count { |l| l[:landed] == true } / n
        },
        hist: {
          income: histogram(inc, 0, 600_000_000, 30),
          death_age: histogram(age, @profile.age, 110, 31),
          happiness: histogram(hap, 0, 100, 25)
        },
        breakdown: avg_breakdown(lives)
      }
    end

    def histogram(values, lo, hi, bins)
      counts = Array.new(bins, 0)
      w = (hi - lo).to_f / bins
      values.each do |v|
        i = ((v - lo) / w).floor.clamp(0, bins - 1)
        counts[i] += 1
      end
      { lo: lo, hi: hi, counts: counts }
    end

    def avg_breakdown(lives)
      keys = lives.first[:breakdown].keys
      keys.to_h { |k| [k, (lives.sum { |l| l[:breakdown][k] } / lives.size.to_f).round] }
    end

    # 中央値にいちばん近い人生（生涯年収と寿命の両方で近いもの）を「あなたの人生」として詳しく出す
    def representative_index(lives, stats)
      mi = stats[:income][:p50].to_f.nonzero? || 1.0
      ma = stats[:death_age][:p50].to_f
      mh = stats[:happiness][:p50].to_f
      lives.each_with_index.min_by do |l, _|
        ((l[:lifetime_income] - mi) / mi).abs + ((l[:death_age] - ma) / 15.0).abs + ((l[:happiness] - mh) / 20.0).abs
      end.last
    end

    # 要因分析：1つの質問だけ平均的な答えに変えて、結果の中央値がどう動くか
    def factors(base_stats)
      base_small = summarize(run_all(FACTOR_RUNS))
      Questions::FACTOR_QUESTIONS.filter_map do |key|
        neutral = Questions::NEUTRAL[key]
        next unless Questions.applies?(Questions.find(key), @profile.answers["status"])
        next if neutral.nil? || Array(@answers[key]).map(&:to_s).sort == Array(neutral).sort
        alt = @answers.merge(key => neutral)
        sim = Simulator.new(Profile.new(alt))
        s = summarize(run_all(FACTOR_RUNS, sim))
        {
          key: key,
          label: Questions.find(key).text,
          answer: answer_label(key, @answers[key]),
          income: base_small[:income][:p50] - s[:income][:p50],
          assets: base_small[:assets][:p50] - s[:assets][:p50],
          age: (base_small[:mean][:age] - s[:mean][:age]).round(1),
          happiness: (base_small[:mean][:happiness] - s[:mean][:happiness]).round(1)
        }
      end.sort_by { |f| -(f[:income].abs / 1_000_000.0 + f[:happiness].abs * 2 + f[:age].abs * 3) }
    end

    # 隠しパラメータ（モテ度）の効果だけを「？？？」として出す
    def hidden_factor
      alt = @answers.merge("mirror" => "hair", "birthday" => "close", "party" => "corner", "line" => "bit")
      base = summarize(run_all(FACTOR_RUNS))
      s = summarize(run_all(FACTOR_RUNS, Simulator.new(Profile.new(alt))))
      (base[:mean][:happiness] - s[:mean][:happiness]).round(1)
    end

    def answer_label(key, value)
      q = Questions.find(key)
      Array(value).map { |v| q.options.find { |o| o.key == v.to_s }&.label }.compact.join("・")
    end

    def call
      lives = run_all
      stats = summarize(lives)
      rep = representative_index(lives, stats)
      detail = @sim.run(life_seed(rep), log: true)
      {
        stats: stats,
        traits: @profile.traits,
        reliability: @profile.reliability,
        representative: rep,
        life: detail,
        factors: factors(stats),
        hidden: hidden_factor,
        entry: @sim.entry_info,
        start_age: @profile.age,
        status: @profile.status,
        edu_adjusted: @profile.edu_adjusted?,
        runs: RUNS
      }
    end

    # 転生ガチャ：別の人生を1つ取り出す
    def life_detail(index, stats = nil)
      detail = @sim.run(life_seed(index), log: true)
      detail
    end
  end
end
