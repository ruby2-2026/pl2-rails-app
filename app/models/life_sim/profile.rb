# 回答 → シミュレーションに使うパラメータ
module LifeSim
  class Profile
    TRAITS = %i[c e a o n].freeze
    # 性格の点数を標準化するときの割り算の値（だいたい ±2 に収まるように）
    TRAIT_SCALE = { c: 4.0, e: 3.0, a: 2.5, o: 3.0, n: 2.5 }.freeze

    attr_reader :answers, :raw

    def initialize(answers)
      @answers = Questions.upgrade(answers)
      @raw = Hash.new(0)
      @sym = {}
      @hobbies = []
      collect
    end

    def collect
      status = @answers["status"]
      Questions::LIST.each do |q|
        next if q.number
        next unless Questions.applies?(q, status) # その人に出していない質問は使わない
        picked = Array(@answers[q.key])
        picked = [q.options.first.key] if picked.empty? # 未回答は先頭（フォームで必須にしている）
        picked.each do |opt_key|
          opt = q.options.find { |o| o.key == opt_key.to_s } || q.options.first
          opt.fx.each do |k, v|
            case v
            when Symbol
              if k == :hobby
                @hobbies << v unless v == :none
              else
                @sym[k] = v
              end
            else
              @raw[k] += v
            end
          end
        end
      end
    end

    def sym(key, default = nil) = @sym.fetch(key, default)
    def hobbies = @hobbies.uniq

    def z(trait)
      (@raw[trait] / TRAIT_SCALE[trait]).clamp(-2.0, 2.0)
    end

    def traits = TRAITS.to_h { |t| [t, z(t).round(2)] }

    # ---- 今の状況 ----
    def age = @answers["age"].to_i.clamp(12, 90)
    def sex = sym(:sex, :all)
    def status = sym(:status, :student_kosen)
    def group = Questions.group_for(status)
    def student? = group == :student
    def worker? = group == :worker
    def jobless? = group == :jobless
    def homemaker? = group == :home
    def retired? = group == :retired
    def nonregular? = status == :nonregular
    def self_employed? = status == :self

    # 学歴（今の学校より下の学歴を選んでいたら、今の学校にそろえる）
    EDU_ORDER = %i[middle high senmon tandai kosen univ grad].freeze
    MIN_EDU = { student_hs: :high, student_kosen: :kosen, student_senmon: :senmon, student_univ: :univ,
                student_grad: :grad }.freeze
    def edu
      e = sym(:edu, :kosen)
      min = MIN_EDU[status]
      return e unless min
      return min if min == :senmon && !%i[senmon tandai kosen univ grad].include?(e)
      return e if min == :senmon
      return e if min == :kosen && %i[kosen univ grad].include?(e)
      EDU_ORDER.index(e) < EDU_ORDER.index(min) ? min : e
    end
    def edu_adjusted? = edu != sym(:edu, :kosen)

    # 働き始める年齢（学生なら卒業する年、社会人ならもう働いている）
    def work_start
      return age if worker?
      return age + 1 if jobless? # 仕事探しは来年から
      return nil if homemaker? || retired?
      grad = Stats::GRAD_AGE[edu]
      age < grad ? grad : age + 1
    end

    def partner_now? = @raw[:partner_now] > 0
    def kids_now = @raw[:kids_now].to_i
    def assets_now = @raw.key?(:assets_now) ? @raw[:assets_now] : 50_000

    def industry_now = sym(:industry_now, :other)
    def size_now = sym(:size_now, :mid)
    def income_now = @raw[:income_now]

    def style = sym(:style, :company)
    def size = sym(:size, worker? ? size_now : :any)
    def industry = sym(:industry, worker? ? industry_now : :other)
    def region = Stats::AREAS.key?(sym(:region)) ? sym(:region) : :matsue
    def area = Stats::AREAS[region]
    def startup? = @raw[:startup] > 0
    def job_change = @raw[:job_change].positive? ? @raw[:job_change] : 0.035
    def retire_age = (@raw[:retire].positive? ? @raw[:retire] : 65).to_i
    def work_hate? = @raw[:work_hate] > 0
    def side_job = @raw[:side_job].to_i
    def patience = (@raw[:patience] / 2.5).clamp(-2.0, 2.0)
    def risk = (@raw[:risk] / 2.0).clamp(-2.0, 2.0)
    def saving = (@raw[:saving] / 2.0).clamp(-2.0, 2.0)
    def impulse = (@raw[:impulse] / 2.0).clamp(-2.0, 2.0)
    def social = (@raw[:social] / 2.0).clamp(-2.0, 2.0)
    def social_level = social >= 0.8 ? 1 : (social <= -0.8 ? -1 : 0)
    # モテ度（隠しパラメータ）: ふるまい + 外向性・協調性・情緒の安定
    def mote = ((@raw[:mote] / 2.0) + 0.3 * z(:e) + 0.2 * z(:a) - 0.2 * z(:n)).clamp(-2.0, 2.0)
    def sleep = (@raw[:sleep].positive? ? @raw[:sleep] : 7).to_i
    def exercise = @raw[:exercise].to_i
    def diet = @raw[:diet].to_i
    def salt = @raw[:salt].to_i
    def sugar = @raw[:sugar].to_i
    def smoke_p = @raw[:smoke_p].positive? ? @raw[:smoke_p] : 0.02
    def drink = sym(:drink, :moderate)
    def commute = sym(:commute, :train)
    def driving = @raw[:driving].positive? ? @raw[:driving] : 1.0
    def abroad = [@raw[:abroad], sym(:region) == :abroad ? 3 : 0].max.to_i
    def abroad_risk = @raw[:abroad_risk]
    def hobby_hours = (@raw[:hobby_hours].positive? ? @raw[:hobby_hours] : 6).to_i
    def hobby_money = @raw[:hobby_money].positive? ? @raw[:hobby_money] : 3_000
    def gacha = @raw[:gacha]
    def gamble = @raw[:gamble]
    def attention_ok? = @raw[:attention_fail].zero?

    # 回答の信頼度：注意チェック + 勤勉性の質問どうしの矛盾
    def reliability
      score = 100
      score -= 35 unless attention_ok?
      c_items = %w[homework meetup trip_prep]
      vals = c_items.map do |k|
        q = Questions.find(k)
        opt = q.options.find { |o| o.key == @answers[k].to_s }
        opt ? opt.fx.fetch(:c, 0) : 0
      end
      spread = vals.max - vals.min
      score -= 10 * [spread - 2, 0].max
      # 計画的なのに締め切りを守らない、など
      score -= 10 if @answers["trip_prep"] == "plan" && @answers["homework"] == "never"
      score -= 10 if @answers["otoshidama"] == "save" && @answers["sale"] == "always"
      score.clamp(20, 100)
    end
  end
end
