# 1人の人生を17歳から1年ずつシミュレーションする
module LifeSim
  class Simulator
    START_AGE = 17
    MAX_AGE = 110
    D = Stats

    def initialize(profile)
      @p = profile
      precompute
    end

    def precompute
      t = @p.traits
      @c, @e, @a, @o, @n = t.values_at(:c, :e, :a, :o, :n)
      @work_start = { kosen: 20, univ: 22, grad: 24 }[@p.edu]
      @trait_income = Math.exp(0.06 * @c + 0.04 * @e - 0.04 * @n + 0.02 * @o - 0.02 * @a)
      @hobby_bonus = @p.hobbies.include?(:making) ? 1.03 : 1.0
      # 規模・業種・地域は重なり合う（東京には大企業やIT企業が多い）ので、掛け合わせた効果を0.6乗して二重計算を防ぐ[仮定]
      structural = D::SIZE_MULT[@p.size] * D::INDUSTRY_MULT[@p.industry] * D::REGION_MULT[@p.region]
      @base_mult = (structural**0.6) * @trait_income * @hobby_bonus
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
      luck = normal(rng, 0, 0.15)
      smoker = rng.rand < @p.smoke_p
      smoke_start = smoker ? 20 + rng.rand(6) : nil
      career = 1.0
      assets = 0.0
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
      retired_at = @p.retire_age
      ev = ->(age, text, kind = :info) { events << { age: age, text: text, kind: kind } if log }

      if log
        ev.(START_AGE, "人生スタート（現在#{START_AGE}歳）", :start)
        case @p.edu
        when :univ then ev.(20, "高専を卒業し、大学3年に編入")
        when :grad then ev.(20, "高専を卒業し、大学に編入。そのまま大学院へ")
        end
      end

      (START_AGE..MAX_AGE).each do |age|
        happy_event = 0.0
        income = 0.0
        working = age >= @work_start && age < retired_at

        # ---- 仕事 ----
        if age == @work_start && log
          ev.(age, @p.startup? ? "起業！（最初は資金集めで苦しむ）" : "就職（#{job_label}）", :work)
        end

        if working
          # 起業（最初から起業 or リスク好きの途中起業）
          if !startup_done && ((@p.startup? && age >= @work_start + 3) ||
                               (!@p.startup? && age.between?(28, 45) && @p.risk > 0.5 && rng.rand < 0.006))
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
          if age.between?(28, 55) && rng.rand < 0.05 * (1 + 0.35 * @c + 0.2 * @e).clamp(0.2, 2.0)
            career *= 1.07
            happy_event += 2
            ev.(age, "昇進（年収 +7%）", :good)
          end
          # 転職
          if age < 50 && age > @work_start && rng.rand < @p.job_change * (1 + 0.2 * @o)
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

          wage = D.wage_monthly(@p.edu, age) * 1000 * D::ANNUAL_FACTOR
          income = wage * @base_mult * career * Math.exp(luck)
          income *= (1.0 + 0.12 * normal(rng)) if @p.region == :abroad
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
        if age == retired_at && age >= @work_start
          rp = D::RETIREMENT_PAY[@p.edu] * 1_000_000 * (D::SIZE_MULT[@p.size]**2) *
               (startup_done ? 0.3 : 1.0)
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
          pension = if earning_years >= 10
                      (D::PENSION_MONTHLY * 12 * (ratio**0.6).clamp(0.6, 1.6))
                    else
                      D::BASIC_PENSION_MONTHLY * 12
                    end
          ev.(age, "年金生活スタート（月 #{man(pension / 12)}）", :info) if age == 65
        end

        # ---- パートナー ----
        if !partner && age.between?(22, 50) && rng.rand < @partner_rate
          partner = true
          partner_age = age
          ev.(age, "パートナーができる", :good)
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
        living = (partner ? D::LIVING_COST_COUPLE_MONTHLY * 0.65 : D::LIVING_COST_SINGLE_MONTHLY) * 12
        living *= 0.95 if age >= retired_at # 家計調査：高齢無職世帯の消費支出は現役世帯の9割強[統計]
        living = 0.0 if age < @work_start # 学生のうちは実家暮らしで生活費は親もち[仮定]
        assets += 300_000 if age >= 18 && age < @work_start # アルバイト代[仮定]
        living *= @save_style
        # 収入が増えると生活水準も上がる（手取り400万円を基準に、その平方根で増減）[仮定]
        living *= ((net / 4_000_000.0)**0.5).clamp(0.75, 1.8) if age >= @work_start && age < retired_at
        hobby = @p.hobby_money * 12 * (age < @work_start ? 0.5 : 1.0)
        gacha = @p.gacha * 12 * (age < @work_start ? 0.5 : 1.0)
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
        if age >= @work_start
          if home_age.nil? && !rent_only && age.between?(30, 45)
            buy_p = partner ? 0.12 : 0.03
            # 頭金が払えて、ローン返済が手取りの25%以内に収まる人だけが買う（住宅ローン審査の目安）[仮定]
            can_buy = assets >= D::HOME_PRICE * 0.1 && D::MORTGAGE_PAYMENT * (partner ? 0.7 : 1.0) <= net * 0.25
            if can_buy && rng.rand < buy_p
              home_age = age
              down = D::HOME_PRICE * 0.1
              assets -= down
              ev.(age, "家を買う（#{man(D::HOME_PRICE)}・35年ローン）", :info)
            end
          end
          rent_only = true if home_age.nil? && age > 45
          share = partner ? 0.7 : 1.0
          housing = if home_age && age < home_age + 35
                      D::MORTGAGE_PAYMENT * share
                    elsif home_age
                      D::HOME_UPKEEP * share
                    else
                      D::RENT_YEARLY * (partner ? 0.7 : 1.0)
                    end
        end
        # 車の買い替え（10年ごと）[仮定]
        car = (age >= 25 && @p.commute != :remote && (age - 25) % 10 == 0 && age < 80) ? D::CAR_PRICE : 0.0
        # 子育て費用：0〜17歳は年60万円、大学の4年間は年200万円（1人あたり約1,900万円）[仮定]
        child_cost = children.sum { |b| k = age - b; k < 18 ? 600_000 : (k < 22 ? 2_000_000 : 0) }
        child_cost *= 0.65 if partner # パートナーと分担[仮定]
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
        if assets <= 0 && age >= @work_start
          # 借金があるときは手取りの1割を返済にまわす。働いている間は最低でも年150万円、老後は年金の範囲で暮らす
          floor = age < retired_at ? 1_500_000 : 0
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
        if age >= 20 && rng.rand < 0.03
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
        h -= 3 if gamble_result < -300_000
        h = h.clamp(0, 100)
        if age >= 20
          happy_sum += h
          happy_n += 1
        end

        series << { age: age, income: income.round, assets: assets.round, happy: h.round(1) } if log

        # ---- 死亡判定 ----
        q = D.base_mortality(age) * @health_hr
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
        breakdown: { tax: tax_total.round, living: living_total.round, hobby: hobby_total.round,
                     gacha: gacha_total.round, gamble: gamble_loss.round, medical: medical_total.round },
        events: log ? events : nil,
        series: log ? series : nil
      }
    end

    def job_label
      ind = { it: "IT", mfg: "メーカー", infra: "インフラ", finance: "金融", public: "公務員", other: "その他の業界" }[@p.industry]
      sz = { large: "大企業", mid: "中堅企業", small: "小さい会社" }[@p.size]
      reg = { tokyo: "東京", metro: "大都市", local: "地元", abroad: "海外" }[@p.region]
      @p.industry == :public ? "#{reg}で公務員" : "#{reg}の#{ind}・#{sz}"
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
