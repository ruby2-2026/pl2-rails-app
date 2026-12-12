# 1人の人生を、今の年齢から1年ずつシミュレーションする
module LifeSim
  class Simulator
    MAX_AGE = 110
    D = Stats

    def initialize(profile)
      @p = profile
      precompute
    end

    def precompute
      t = @p.traits
      @c, @e, @a, @o, @n = t.values_at(:c, :e, :a, :o, :n)
      @start = @p.age
      @sex = @p.sex
      @edu = @p.edu
      @work_start = @p.work_start || 999
      @trait_income = Math.exp(0.06 * @c + 0.04 * @e - 0.04 * @n + 0.02 * @o - 0.02 * @a)
      @hobby_bonus = @p.hobbies.include?(:making) ? 1.03 : 1.0
      @person_mult = @trait_income * @hobby_bonus
      plan_jobs
      health = D::DRINK_HR[@p.drink] * D::SLEEP_HR[@p.sleep] * D::EXERCISE_HR[@p.exercise] *
               D::SOCIAL_HR[@p.social_level] * D::DIET_HR[@p.diet.clamp(-1, 1)] *
               D::SALT_HR[@p.salt.clamp(-1, 1)] * D::SUGAR_HR[@p.sugar.clamp(0, 2)]
      @health_hr = health / D::POPULATION_HR
      accident_mult = D::COMMUTE_ACCIDENT[@p.commute] * @p.driving
      @accident_extra = (accident_mult - 1.0) * D::TRAFFIC_DEATH_RATE
      @abroad_extra = (@p.abroad * 1.0e-5) + (@p.abroad_risk * 1.0e-5) +
                      (@p.hobbies.include?(:outdoor) ? 1.5e-5 : 0)
      # 貯蓄のうち株式などの割合：家計調査2024で有価証券は貯蓄の約19%[統計]。リスク好き・がまん強い人ほど増やす[仮定]
      @invest_share = (0.19 + 0.2 * @p.risk + 0.12 * @p.patience).clamp(0.0, 0.9)
      @save_style = 1.0 + 0.06 * @p.impulse - 0.04 * @p.saving
      @partner_rate = (0.055 * Math.exp(0.35 * @p.mote)).clamp(0.01, 0.15)
      @happy_traits = -4.0 * @n + 3.0 * @e + 1.5 * @c + 1.0 * @a
      @happy_hobby = hobby_happiness
      @happy_sleep = { 5 => -5, 6 => -2, 7 => 0, 8 => 1, 9 => -2 }[@p.sleep]
      @happy_exercise = { 0 => -1, 1 => 1.5, 2 => 2.5 }[@p.exercise]
    end

    # ---- 就職・転職の計画 ----
    Job = Struct.new(:industry, :size, :kind) # kind: :regular / :nonregular / :freelance / :startup

    # 規模・業種・地域は重なり合う（東京には大企業やIT企業が多い）ので、掛け合わせた効果を0.6乗して二重計算を防ぐ[仮定]
    def structural(job)
      # 島根の賃金水準（男女別）と、県内の地域差をかける
      (D::SIZE_MULT[job.size] * D::INDUSTRY_MULT[job.industry])**0.6 * @p.area[:income] *
        D::SHIMANE_WAGE_MULT.fetch(@sex, 0.83)
    end

    # 業種と性格の相性（-1〜+1くらい）
    def fit_for(industry)
      D::INDUSTRY_FIT.fetch(industry, {}).sum { |t, w| w * @p.z(t) }.clamp(-1.5, 1.5)
    end

    # 志望先に入れる確率（性格・学歴・業種・規模から）
    def entry_probability(job, midcareer: false)
      base = job.industry == :public ? D::ENTRY_PUBLIC : D::ENTRY_BASE[job.size]
      logit = Math.log(base / (1 - base))
      # 住む地域：大企業の多さ・地域で強い業種
      logit += Math.log(@p.area[:large]) if job.size == :large && job.industry != :public
      logit += Math.log(@p.area[:boost].fetch(job.industry, 1.0))
      logit += Math.log(D::ENTRY_INDUSTRY.fetch(job.industry, 1.0)) unless job.industry == :public
      logit += Math.log(D::ENTRY_EDU.fetch(@edu, 1.0))
      logit += D::ENTRY_TRAIT.sum { |t, w| w * @p.z(t) }
      logit += Math.log(D::ENTRY_MIDCAREER) if midcareer
      (1.0 / (1.0 + Math.exp(-logit))).clamp(0.02, 0.98)
    end

    # 志望先に入れなかったときの行き先
    def fallback(job)
      return Job.new(:other, :mid, :regular) if job.industry == :public
      Job.new(job.industry, { large: :mid, mid: :small, small: :small }[job.size], job.kind)
    end

    def plan_jobs
      size = @p.size == :any ? :mid : @p.size
      kind = case @p.style
             when :parttime then :nonregular
             when :freelance then :freelance
             when :startup then :startup
             else :regular
             end
      if @p.worker?
        now_kind = @p.self_employed? ? :freelance : (@p.nonregular? ? :nonregular : :regular)
        @job_now = Job.new(@p.industry_now, @p.size_now, now_kind)
        target_size = @p.size == :any ? @p.size_now : @p.size
        @target = Job.new(@p.industry, target_size, now_kind == :freelance ? :freelance : :regular)
        @wants_change = @target.industry != @job_now.industry || @target.size != @job_now.size ||
                        (now_kind == :nonregular)
        @wants_change = false if now_kind == :freelance && @target.industry == @job_now.industry
        @entry_p = @wants_change ? entry_probability(@target, midcareer: true) : nil
        # 非正規から正社員への応募はさらに入りにくい（オッズ0.4倍）[仮定]
        if @entry_p && now_kind == :nonregular
          o = @entry_p / (1 - @entry_p) * 0.4
          @entry_p = o / (1 + o)
        end
        # 今の年収から「その人の実力」を逆算する
        model = D.wage_monthly(@edu, @start, @sex) * 1000 * D::ANNUAL_FACTOR * structural(@job_now) * @person_mult *
                (now_kind == :nonregular ? D::NONREGULAR_MULT : 1.0)
        @career0 = (@p.income_now / model).clamp(0.25, 4.0)
      elsif @p.student? || @p.jobless?
        @target = Job.new(@p.industry, size, kind)
        @wants_change = false
        @entry_p = %i[regular].include?(kind) ? entry_probability(@target, midcareer: @p.jobless?) : nil
        @career0 = 1.0
      else
        @target = nil
        @entry_p = nil
        @career0 = 1.0
      end
      @fit_target = @target ? fit_for(@target.industry) : 0.0
    end

    attr_reader :entry_p, :target

    def entry_info
      return nil unless @entry_p
      {
        target: job_label(@target), p: @entry_p.round(3), fallback: job_label(fallback(@target)),
        # 社会人は2回チャレンジするので、どちらかで受かる確率も出す
        p_total: (@p.worker? ? 1 - (1 - @entry_p)**2 : @entry_p).round(3),
        midcareer: @p.worker? || @p.jobless?, fit: @fit_target.round(2), current: @job_now && job_label(@job_now)
      }
    end

    def hobby_happiness
      h = @p.hobbies
      score = 0.0
      table = { game: 2.0, sports: 2.5, music: 2.0, reading: 1.5, making: 2.0, cooking: 1.5,
                oshi: 3.0, outdoor: 2.5, sns: 0.5 }
      h.first(4).each { |k| score += table.fetch(k, 0) }
      score -= 3.0 if h.include?(:sns) && @p.hobby_hours >= 15
      score -= 2.5 if h.include?(:game) && @p.hobby_hours >= 25
      score -= 2.0 if h.empty?
      score -= 2.0 if @p.gacha >= 15_000
      score
    end

    def normal(rng, mean = 0.0, sd = 1.0)
      u1 = 1.0 - rng.rand
      u2 = rng.rand
      mean + sd * Math.sqrt(-2.0 * Math.log(u1)) * Math.cos(2 * Math::PI * u2)
    end

    # log: true のときは毎年の記録とできごとを返す
    def run(seed, log: false)
      rng = Random.new(seed)
      # 今の年収がわかっている人は、運のぶれを小さくする
      luck = normal(rng, 0, @p.worker? ? 0.05 : 0.15)
      smoker = rng.rand < @p.smoke_p
      smoke_start = smoker ? (@start >= 20 ? [20, @start - 10].max : 20 + rng.rand(6)) : nil
      career = @career0
      assets = @p.assets_now.to_f
      lifetime = 0.0
      partner = false
      partner_age = nil
      children = [] # 子どもが生まれた年齢
      home_age = nil # 家を買った年齢
      rent_only = false
      earnings_sum = 0.0
      earning_years = 0
      peak_income = 0.0
      happy_sum = 0.0
      happy_n = 0
      bankrupt = false
      ever_10m = false
      startup_done = false
      startup_success = nil
      cause = nil
      death_age = nil
      events = []
      series = []
      gacha_total = 0.0
      gamble_loss = 0.0
      tax_total = 0.0
      living_total = 0.0
      hobby_total = 0.0
      medical_total = 0.0
      retired_at = if @p.retired? then @start
                   elsif @p.homemaker? then 65
                   else [@p.retire_age, @start + 1].max
                   end
      ev = ->(age, text, kind = :info) { events << { age: age, text: text, kind: kind } if log }
      job = @job_now # 今の仕事（まだなければ nil）
      landed = nil # 志望先に入れたか
      regular_years = 0
      fit = @job_now ? fit_for(@job_now.industry) : 0.0
      # 社会人は、これまで働いてきた分の年金記録があるとみなす[仮定]
      if @p.worker?
        past = [@start - D::GRAD_AGE[@edu], 0].max
        earning_years = past
        earnings_sum = @p.income_now * 0.85 * past
        regular_years = job.kind == :freelance ? 0 : past
      elsif @p.retired?
        earning_years = 40
        earnings_sum = 5_000_000 * 40.0
        regular_years = 40
      end
      if @p.partner_now? || @p.homemaker?
        partner = true
        partner_age = @start - 2
      end
      @p.kids_now.times { |i| children << [[@start - 2, 31].min + 3 * i, @start].min }
      # 学生のうちは働き始めるまで、無職の人は仕事が見つかるまで
      job_search = @p.jobless?

      # 46歳以上から始める人は、持ち家（ローン完済）か賃貸かを最初に決める（持ち家は約6割）[仮定]
      if @start > 45 && !@p.student?
        if rng.rand < 0.6
          home_age = @start - 36
        else
          rent_only = true
        end
      end

      ev.(@start, "人生スタート（現在#{@start}歳・#{status_label}）", :start)
      if log && @p.student? && @work_start < 999 && @work_start > @start
        ev.(@work_start, "#{edu_label(@edu)}を卒業", :info)
      end

      (@start..MAX_AGE).each do |age|
        happy_event = 0.0
        income = 0.0

        # ---- 就職（学生が卒業したとき・無職の人が仕事を見つけたとき） ----
        if job.nil? && age >= @work_start && age < retired_at && @target
          found = !job_search || rng.rand < (0.5 * Math.exp(0.3 * @c + 0.2 * @e - 0.2 * @n)).clamp(0.1, 0.9)
          if found
            if @entry_p
              if rng.rand < @entry_p
                job = @target.dup
                landed = true
                happy_event += 4
                ev.(age, "第一志望に就職！（#{job_label(job)}・入れる確率#{(@entry_p * 100).round}%）", :good)
                ev.(age, "Rubyのまち松江でエンジニアになる", :good) if @p.region == :matsue && job.industry == :it
              else
                job = fallback(@target)
                landed = false
                happy_event -= 3
                ev.(age, "第一志望（#{job_label(@target)}）はダメで、#{job_label(job)}に就職", :bad)
              end
            else
              job = @target.dup
              text = { startup: "起業！（最初は資金集めで苦しむ）", freelance: "フリーランスとして働き始める",
                       nonregular: "アルバイト・パートで働き始める（#{industry_label(job.industry)}）" }.fetch(job.kind, "就職（#{job_label(job)}）")
              ev.(age, text, :work)
            end
            fit = fit_for(job.industry)
          end
        end

        # ---- 社会人の転職チャレンジ（来年と3年後の2回）[仮定] ----
        if @wants_change && job && job == @job_now && [@start + 1, @start + 3].include?(age) && age < retired_at
          if rng.rand < @entry_p
            job = @target.dup
            landed = true
            career *= 0.97 # 新しい職場で最初は少し下がる[仮定]
            fit = fit_for(job.industry)
            happy_event += 4
            ev.(age, "転職して#{job_label(job)}へ（成功確率#{(@entry_p * 100).round}%）", :good)
          elsif age == @start + 3
            landed = false
            happy_event -= 2
            ev.(age, "#{job_label(@target)}への転職はうまくいかず、今の仕事を続ける", :bad)
          end
        end
        # 非正規から正社員へ（年4%、勤勉な人ほど上がる）[仮定]
        if job&.kind == :nonregular && @p.style != :parttime && age < 50 && rng.rand < 0.04 * (1 + 0.3 * @c).clamp(0.3, 1.8)
          job = Job.new(job.industry, job.size, :regular)
          ev.(age, "正社員になる", :good)
        end

        working = !job.nil? && age < retired_at

        if working
          # 起業（最初から起業 or リスク好きの途中起業）
          if !startup_done && ((job.kind == :startup && age >= @work_start + 3) ||
                               (job.kind != :startup && age.between?(28, 45) && @p.risk > 0.5 && rng.rand < 0.006))
            startup_done = true
            success_p = 0.22 + 0.05 * @c + 0.03 * @o
            if rng.rand < success_p
              startup_success = true
              boost = 1.8 + rng.rand * 2.5
              career *= boost
              happy_event += 6
              ev.(age, "起業した会社が軌道に乗る（年収 ×#{boost.round(1)}）", :lucky)
            else
              startup_success = false
              loss = 2_000_000 + rng.rand * 6_000_000
              assets -= loss
              career *= 0.8
              happy_event -= 10
              ev.(age, "起業に失敗、#{man(loss)}の借金を背負う", :bad)
            end
          end

          # 昇進
          if job.kind == :regular && age.between?(28, 55) &&
             rng.rand < 0.05 * (1 + 0.35 * @c + 0.2 * @e + 0.2 * fit).clamp(0.2, 2.0)
            career *= 1.07
            happy_event += 2
            ev.(age, "昇進（年収 +7%）", :good)
          end
          # 転職
          if job.kind == :regular && age < 50 && age > @work_start && rng.rand < @p.job_change * (1 + 0.2 * @o)
            m = Math.exp(normal(rng, 0.03 + 0.02 * @c, 0.12 + 0.04 * [@p.risk, 0].max))
            career *= m
            ev.(age, m >= 1 ? "転職成功（年収 +#{((m - 1) * 100).round}%）" : "転職したが年収ダウン（#{((m - 1) * 100).round}%）",
                m >= 1 ? :good : :bad)
          end
          # 失業
          layoff = rng.rand < 0.008 * (1 - 0.25 * @c).clamp(0.3, 1.7)
          # 病気で休む（生活習慣でリスクが変わる）
          sick_p = 0.004 * Math.exp((age - 40) / 15.0) * @health_hr * (smoker && age >= smoke_start.to_i ? 1.6 : 1.0)
          sick = rng.rand < sick_p

          wage = D.wage_monthly(@edu, age, @sex) * 1000 * D::ANNUAL_FACTOR
          income = wage * structural(job) * @person_mult * career * Math.exp(luck)
          income *= D::NONREGULAR_MULT if job.kind == :nonregular
          # フリーランスは年ごとの収入のぶれが大きい[仮定]
          income *= Math.exp(normal(rng, -0.05, 0.3)) if job.kind == :freelance
          income *= (1.0 + 0.12 * normal(rng)) if @p.region == :abroad
          regular_years += 1 if %i[regular nonregular].include?(job.kind)
          if layoff
            income *= 0.5
            career *= 0.95
            happy_event -= 8
            ev.(age, "会社の業績悪化でリストラ（その年の年収半分）", :bad)
          end
          if sick
            income *= 0.6
            cost = 200_000 + rng.rand * 600_000
            assets -= cost
            medical_total += cost
            happy_event -= 10
            ev.(age, "病気で長期休業（年収 −40%・医療費 #{man(cost)}）", :bad)
          end
          # 副業
          if @p.side_job > 0
            side = @p.side_job * rng.rand * 300_000 * (@p.hobbies.include?(:making) ? 1.5 : 1.0)
            if rng.rand < 0.01 * @p.side_job
              side += 2_000_000
              ev.(age, "副業がバズって +200万円", :lucky)
            end
            income += side
          end
          if income >= 10_000_000 && !ever_10m
            ever_10m = true
            ev.(age, "年収1,000万円の大台に到達", :good)
          end
        end

        # 退職
        if age == retired_at && job && !@p.retired?
          # 退職金は正社員として働いた年数に比例（35年で満額）[仮定]
          rp = job.kind == :regular ? D.retirement_pay(@edu) * 1_000_000 * (D::SIZE_MULT[job.size]**2) *
                                      (regular_years / 35.0).clamp(0.0, 1.0) * (startup_done ? 0.3 : 1.0) : 0.0
          assets += rp
          income += 0 # 退職金は生涯年収には入れない（ユースフル労働統計の「定年まで」に合わせる）
          happy_event += 2
          ev.(age, "退職（退職金 #{man(rp)}）", :work)
        end

        # 年金（65歳から）
        pension = 0.0
        if age >= 65
          avg = earning_years > 0 ? earnings_sum / earning_years : 0
          ratio = (avg / 5_000_000.0).clamp(0.0, 3.0)
          pension = if regular_years >= 10
                      (D::PENSION_MONTHLY * 12 * (ratio**0.6).clamp(0.6, 1.6))
                    else
                      D::BASIC_PENSION_MONTHLY * 12
                    end
          ev.(age, "年金生活スタート（月 #{man(pension / 12)}）", :info) if age == [65, @start].max
        end

        # ---- パートナー ----
        if !partner && age.between?(22, 50) && rng.rand < @partner_rate
          partner = true
          partner_age = age
          ev.(age, @p.region == :izumo ? "パートナーができる（出雲大社のご縁？）" : "パートナーができる", :good)
          happy_event += 3
        end
        # 子ども（パートナーができてから数年のうちに、確率で）[仮定]
        if partner && age.between?(partner_age + 1, [partner_age + 8, 45].min) && children.size < 3
          p_child = children.empty? ? 0.2 : 0.12
          if rng.rand < p_child
            children << age
            happy_event += 3
            ev.(age, children.size == 1 ? "第一子が生まれる" : "第#{children.size}子が生まれる", :good)
          end
        end

        # ---- お金の出入り ----
        if income > 0
          earnings_sum += income
          earning_years += 1
          lifetime += income
          peak_income = income if income > peak_income
        end
        gross = income + pension
        net = gross * D.net_ratio(gross)
        tax_total += gross - net
        # パートナーがいる場合、世帯の生活費の65%を負担する（共働きでも収入差があるため）[仮定]
        cost_share = @p.homemaker? ? 0.0 : 0.65 # 専業主婦・主夫の生活費・子育て・住まいはパートナーの収入でまかなう[仮定]
        living = (partner ? D::LIVING_COST_COUPLE_MONTHLY * cost_share : D::LIVING_COST_SINGLE_MONTHLY) * 12
        living *= 0.95 if age >= retired_at # 家計調査：高齢無職世帯の消費支出は現役世帯の9割強[統計]
        student_now = @p.student? && age < @work_start
        assets += 360_000 if @p.homemaker? && age < 65 # 家計から自分のお小遣い 月3万円[仮定]
        living = 0.0 if student_now # 学生のうちは実家暮らしで生活費は親もち[仮定]
        assets += 300_000 if student_now && age >= 18 # アルバイト代[仮定]
        living *= 0.5 if job.nil? && @p.jobless? # 仕事が見つかるまでは実家・家族の助けで暮らす[仮定]
        living *= @save_style
        # 収入が増えると生活水準も上がる（手取り400万円を基準に、その平方根で増減）[仮定]
        living *= ((net / 4_000_000.0)**0.5).clamp(0.75, 1.8) if working
        hobby = @p.hobby_money * 12 * (student_now ? 0.5 : 1.0)
        gacha = @p.gacha * 12 * (student_now ? 0.5 : 1.0)
        stake = @p.gamble * 12 * (age >= 20 ? 1.0 : 0.0)
        gamble_result = stake > 0 ? stake * (D::GAMBLING_RETURN + normal(rng, 0, 0.35)).clamp(0.0, 3.0) - stake : 0.0
        smoke_cost = smoker && age >= smoke_start.to_i ? 220_000 : 0
        drink_cost = @p.drink == :heavy && age >= 20 ? 150_000 : 0
        if assets < 0
          # 借金があると節約する[仮定]
          living *= 0.9
          hobby *= 0.5
          gacha *= 0.5
        end
        # 住まい：家を買うか、ずっと賃貸か[仮定]
        housing = 0.0
        if !student_now && (job || @p.retired? || @p.homemaker?)
          if home_age.nil? && !rent_only && age.between?(30, 45)
            buy_p = partner ? 0.12 : 0.03
            # 頭金が払えて、ローン返済が手取りの25%以内に収まる人だけが買う（住宅ローン審査の目安）[仮定]
            can_buy = assets >= D::HOME_PRICE * 0.1 && D::MORTGAGE_PAYMENT * (partner ? 0.7 : 1.0) <= [net, 2_000_000].max * 0.25
            if can_buy && rng.rand < buy_p
              home_age = age
              down = D::HOME_PRICE * 0.1
              assets -= down
              ev.(age, "家を買う（#{man(D::HOME_PRICE)}・35年ローン）", :info)
            end
          end
          rent_only = true if home_age.nil? && age > 45
          share = partner ? 0.7 : 1.0
          share = 0.0 if @p.homemaker?
          housing = if home_age && age < home_age + 35
                      D::MORTGAGE_PAYMENT * share
                    elsif home_age
                      D::HOME_UPKEEP * share
                    else
                      D::RENT_YEARLY * share
                    end
        end
        # 車の買い替え（10年ごと）[仮定]
        car = (!@p.homemaker? && age >= 25 && @p.commute != :remote && (age - 25) % 10 == 0 && age < 80) ? D::CAR_PRICE : 0.0
        # 子育て費用：0〜17歳は年60万円、大学の4年間は年200万円（1人あたり約1,900万円）[仮定]
        child_cost = children.sum { |b| k = age - b; k < 18 ? 600_000 : (k < 22 ? 2_000_000 : 0) }
        child_cost *= cost_share if partner # パートナーと分担[仮定]
        # 80歳以降の医療・介護費[仮定]
        care_cost = age >= 80 ? 300_000 + (age - 80) * 20_000 : 0
        # 貯金がないときは、生活費・住居・車・教育費を収入の範囲に切り詰める（最低でも年150万円は必要）[仮定]
        # ※ガチャ・ギャンブル・タバコ・酒・趣味は切り詰めない＝やめられない出費として借金の原因になる
        needs = living + child_cost + care_cost + housing + car
        # 老後は「年金＋貯金を95歳までに分けて使える額」までに生活を合わせる（貯金が減ると節約する）[仮定]
        if age >= retired_at && assets > 0
          allowance = net + assets / [95 - age, 5].max - hobby - gacha - smoke_cost - drink_cost
          if needs > allowance && allowance > 0
            f = allowance / needs
            living *= f; child_cost *= f; housing *= f; car *= f; care_cost *= f
          end
        end
        if assets <= 0 && !student_now
          # 借金があるときは手取りの1割を返済にまわす。働いている間は最低でも年150万円、老後は年金の範囲で暮らす
          floor = working ? 1_500_000 : 0
          budget = [net * (assets < 0 ? 0.9 : 1.0) - hobby - gacha - smoke_cost - drink_cost, floor].max
          if needs > budget
            f = budget / needs
            living *= f; child_cost *= f; housing *= f; car *= f; care_cost *= f
          end
        end
        spend = living + hobby + gacha + smoke_cost + drink_cost + child_cost + care_cost + housing + car
        living_total += living + child_cost + care_cost + housing + car
        hobby_total += hobby
        gacha_total += gacha
        gamble_loss -= gamble_result
        if gamble_result > 1_000_000 && log
          ev.(age, "ギャンブルで大勝ち（+#{man(gamble_result)}）", :lucky)
        elsif gamble_result < -600_000 && log
          ev.(age, "ギャンブルで大負け（#{man(gamble_result)}）", :bad)
        end

        # 臨時収入・急な出費（運）
        if rng.rand < 0.01
          windfall = 500_000 + rng.rand * 2_500_000
          assets += windfall
          ev.(age, "思わぬ臨時収入 +#{man(windfall)}（遺産・懸賞など）", :lucky)
        end
        if age >= 20 && !student_now && rng.rand < 0.03
          hit = 300_000 + rng.rand * 1_700_000
          assets -= hit
          ev.(age, "急な出費 #{man(-hit)}（車の故障・引っ越しなど）", :bad)
        end

        # 資産運用
        if assets > 0
          r = @invest_share * normal(rng, D::STOCK_MEAN, D::STOCK_SD) + (1 - @invest_share) * D::CASH_RATE
          if log && @invest_share > 0.3 && assets > 5_000_000
            ev.(age, "株価暴落で資産 #{((r) * 100).round}%", :bad) if r < -0.2
          end
          assets *= (1 + r)
        else
          assets *= 1.05 # 借金には利息がつく[仮定]
        end
        assets += net + gamble_result - spend
        bankrupt = true if age >= retired_at && assets < -1_000_000 # 老後に貯金が尽き、借金が100万円を超えた
        if assets < -15_000_000
          # 借金が1,500万円を超えたら自己破産（借金は0に、幸福度は大きく下がる）
          assets = 0.0
          bankrupt = true
          happy_event -= 15
          ev.(age, "借金が返せなくなり自己破産", :bad)
        end

        # ---- 幸福度 ----
        hh_income = net + (partner ? net * 0.6 : 0)
        money = 5.0 * Math.log2([hh_income, 1_000_000].max / 3_500_000.0)
        money = money.clamp(-12.0, 12.0)
        money -= 6 if assets < -1_000_000
        h = D::HAPPINESS_BASE + money + @happy_traits + 3.5 * @p.social + (partner ? 3 : 0) +
            @happy_sleep + @happy_exercise + @happy_hobby + happy_event + normal(rng, 0, 3)
        h -= 4 if working && @p.work_hate?
        h += 3 * fit if working # 業種と性格の相性[仮定]
        h -= 3 if gamble_result < -300_000
        h = h.clamp(0, 100)
        if age >= 20
          happy_sum += h
          happy_n += 1
        end

        series << { age: age, income: income.round, assets: assets.round, happy: h.round(1) } if log

        # ---- 死亡判定 ----
        q = D.base_mortality(age, @sex) * @health_hr
        q *= D::SMOKING_HR if smoker && age >= smoke_start + 10 # 喫煙の影響は数年遅れて出る[仮定]
        acc = [@accident_extra, -0.6 * D::TRAFFIC_DEATH_RATE].max + @abroad_extra
        if rng.rand < acc + 0.0
          death_age = age
          cause = :accident
        elsif rng.rand < q
          death_age = age
          cause = age >= 85 ? :old : :illness
        end
        break if death_age
      end
      death_age ||= MAX_AGE
      cause ||= :old

      if log
        ev.(death_age, "#{death_age}歳で人生を終える（#{cause_label(cause)}）", :end)
      end

      {
        lifetime_income: lifetime.round,
        assets_at_death: assets.round,
        death_age: death_age,
        cause: cause,
        happiness: happy_n > 0 ? (happy_sum / happy_n).round(1) : 0.0,
        bankrupt: bankrupt,
        ever_10m: ever_10m,
        peak_income: peak_income.round,
        smoker: smoker,
        partner: partner,
        children: children.size,
        home: !home_age.nil?,
        startup: startup_success,
        landed: landed,
        breakdown: { tax: tax_total.round, living: living_total.round, hobby: hobby_total.round,
                     gacha: gacha_total.round, gamble: gamble_loss.round, medical: medical_total.round },
        events: log ? events : nil,
        series: log ? series : nil
      }
    end

    INDUSTRY_LABEL = { it: "IT", mfg: "メーカー", infra: "インフラ", build: "建設", trade: "商社・小売",
                       finance: "金融", research: "研究・専門職", service: "サービス・エンタメ", transport: "運輸",
                       food: "飲食・宿泊", medical: "医療・福祉", education: "教育", public: "公務員",
                       other: "その他の業界" }.freeze

    def industry_label(ind) = INDUSTRY_LABEL.fetch(ind, "その他")

    def job_label(job)
      return "起業" if job.kind == :startup
      return "フリーランス（#{industry_label(job.industry)}）" if job.kind == :freelance
      reg = @p.area[:short]
      return "#{reg}で公務員" if job.industry == :public
      sz = { large: "大企業", mid: "中堅企業", small: "小さい会社" }[job.size]
      "#{reg}の#{industry_label(job.industry)}・#{sz}#{job.kind == :nonregular ? '（非正規）' : ''}"
    end

    def edu_label(edu)
      { middle: "中学", high: "高校", senmon: "専門学校", kosen: "高専", tandai: "短大", univ: "大学", grad: "大学院" }[edu]
    end

    def status_label
      { student_jh: "中学生", student_hs: "高校生", student_kosen: "高専生", student_senmon: "専門学校生・短大生",
        student_univ: "大学生", student_grad: "大学院生", employee: "正社員", nonregular: "非正規で働く",
        self: "自営業・フリーランス", jobless: "無職", homemaker: "専業主婦・主夫", retired: "年金生活" }[@p.status]
    end

    def cause_label(cause)
      { accident: "事故", illness: "病気", old: "老衰など" }[cause]
    end

    def man(yen)
      v = (yen / 10_000.0).round
      v.abs >= 10_000 ? format("%.2f億円", v / 10_000.0) : "#{v.to_s.gsub(/(\d)(?=(\d{3})+$)/, '\1,')}万円"
    end
  end
end
