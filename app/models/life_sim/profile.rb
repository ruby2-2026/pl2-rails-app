# 回答 → シミュレーションに使うパラメータ
module LifeSim
  class Profile
    TRAITS = %i[c e a o n].freeze
    # 性格の点数を標準化するときの割り算の値（だいたい ±2 に収まるように）
    TRAIT_SCALE = { c: 4.0, e: 3.0, a: 2.5, o: 3.0, n: 2.5 }.freeze

    attr_reader :answers, :raw

    def initialize(answers)
      @answers = answers.transform_keys(&:to_s)
      @raw = Hash.new(0)
      @sym = {}
      @hobbies = []
      collect
    end

    def collect
      Questions::LIST.each do |q|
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

    def edu = sym(:edu, :kosen)
    def size = sym(:size, :mid)
    def industry = sym(:industry, :other)
    def region = sym(:region, :metro)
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
