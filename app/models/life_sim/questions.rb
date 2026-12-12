# アンケート（最初に年齢・性別・今の状況を聞き、状況によって出す質問を変える）
# fx に書いた値が Profile に足し込まれる（性格は c:勤勉性 e:外向性 a:協調性 o:開放性 n:神経症傾向）
module LifeSim
  module Questions
    # only: その質問を出す状況のグループ（nil ならみんな）
    Q = Struct.new(:key, :section, :text, :options, :multi, :only, :number, :hint, keyword_init: true)
    O = Struct.new(:key, :label, :fx, keyword_init: true)

    def self.o(key, label, fx = {})
      O.new(key: key.to_s, label: label, fx: fx)
    end

    # 今の状況 → グループ
    STATUS_GROUP = {
      "student_jh" => :student, "student_hs" => :student, "student_kosen" => :student,
      "student_senmon" => :student, "student_univ" => :student, "student_grad" => :student,
      "employee" => :worker, "nonregular" => :worker, "self" => :worker,
      "jobless" => :jobless, "homemaker" => :home, "retired" => :retired
    }.freeze
    WORKING_FUTURE = %i[student worker jobless].freeze

    INDUSTRY_OPTIONS = [
      [:it, "IT・ソフトウェア"], [:mfg, "メーカー・製造"], [:infra, "電力・ガス・水道"], [:build, "建設"],
      [:trade, "商社・卸売・小売"], [:finance, "金融・保険"], [:research, "研究・設計・専門職"],
      [:service, "サービス・エンタメ"], [:transport, "運輸・物流"], [:food, "飲食・宿泊"],
      [:medical, "医療・福祉"], [:education, "教育"], [:public, "公務員"], [:other, "その他"]
    ].freeze

    LIST = [
      # ===== 0. いまの状況 =====
      Q.new(key: "age", section: "いまの状況", text: "今の年齢は？", number: { min: 12, max: 90 }, hint: "歳"),
      Q.new(key: "sex", section: "いまの状況", text: "性別は？（賃金と寿命の統計を男女別に使います）", options: [
        o(:male, "男性", sex: :male),
        o(:female, "女性", sex: :female),
        o(:other, "答えない（男女の平均で計算）", sex: :all)
      ]),
      Q.new(key: "status", section: "いまの状況", text: "今、何をしている？", options: [
        o(:student_jh, "中学生", status: :student_jh),
        o(:student_hs, "高校生", status: :student_hs),
        o(:student_kosen, "高専生", status: :student_kosen),
        o(:student_senmon, "専門学校生・短大生", status: :student_senmon),
        o(:student_univ, "大学生", status: :student_univ),
        o(:student_grad, "大学院生", status: :student_grad),
        o(:employee, "会社員・公務員（正社員）", status: :employee),
        o(:nonregular, "パート・アルバイト・派遣・契約社員", status: :nonregular),
        o(:self, "自営業・フリーランス・経営者", status: :self),
        o(:jobless, "無職・仕事を探している", status: :jobless),
        o(:homemaker, "専業主婦・主夫", status: :homemaker),
        o(:retired, "退職して年金生活", status: :retired)
      ]),
      Q.new(key: "region", section: "いまの状況", text: "島根のどこに住む？（住んでいる・住みたい）", options: [
        o(:matsue, "松江市", region: :matsue),
        o(:izumo, "出雲市", region: :izumo),
        o(:yasugi, "安来市・雲南市・奥出雲町・飯南町", region: :yasugi),
        o(:hamada, "浜田市・江津市", region: :hamada),
        o(:oda, "大田市・川本町・美郷町・邑南町", region: :oda),
        o(:masuda, "益田市・津和野町・吉賀町", region: :masuda),
        o(:oki, "隠岐（隠岐の島町・海士町・西ノ島町・知夫村）", region: :oki)
      ]),
      Q.new(key: "edu", section: "いまの状況", text: "最終学歴は？（学生は卒業する予定のもの）", options: [
        o(:middle, "中学", edu: :middle),
        o(:high, "高校", edu: :high),
        o(:senmon, "専門学校", edu: :senmon),
        o(:kosen, "高専", edu: :kosen),
        o(:tandai, "短大", edu: :tandai),
        o(:univ, "大学（高専からの編入も）", edu: :univ),
        o(:grad, "大学院", edu: :grad)
      ]),
      Q.new(key: "family", section: "いまの状況", text: "パートナー（結婚相手・恋人）は？", options: [
        o(:none, "いない"),
        o(:partner, "いる", partner_now: 1),
        o(:married, "結婚している", partner_now: 1)
      ]),
      Q.new(key: "kids", section: "いまの状況", text: "子どもは？", options: [
        o(:k0, "いない", kids_now: 0),
        o(:k1, "1人", kids_now: 1),
        o(:k2, "2人", kids_now: 2),
        o(:k3, "3人以上", kids_now: 3)
      ]),
      Q.new(key: "assets_now", section: "いまの状況", text: "今の貯金は？（自分の分だけ）", options: [
        o(:debt, "借金がある（約200万円）", assets_now: -2_000_000),
        o(:zero, "ほぼない", assets_now: 50_000),
        o(:a100, "100万円未満", assets_now: 500_000),
        o(:a500, "100万〜500万円", assets_now: 3_000_000),
        o(:a1000, "500万〜1,000万円", assets_now: 7_500_000),
        o(:a3000, "1,000万〜3,000万円", assets_now: 20_000_000),
        o(:a3000p, "3,000万円以上", assets_now: 50_000_000)
      ]),

      # ===== 1. 今の仕事（働いている人だけ） =====
      Q.new(key: "industry_now", section: "今の仕事", text: "今の仕事の業種は？", only: [:worker],
            options: INDUSTRY_OPTIONS.map { |k, l| o(k, l, industry_now: k) }),
      Q.new(key: "size_now", section: "今の仕事", text: "今の職場の規模は？", only: [:worker], options: [
        o(:large, "大企業（1,000人以上）", size_now: :large),
        o(:mid, "中堅（100〜999人）", size_now: :mid),
        o(:small, "小さい会社・個人", size_now: :small)
      ]),
      Q.new(key: "income_now", section: "今の仕事", text: "今の年収（税金を引く前）は？", only: [:worker], options: [
        o(:i150, "200万円未満", income_now: 1_500_000),
        o(:i250, "200万〜300万円", income_now: 2_500_000),
        o(:i350, "300万〜400万円", income_now: 3_500_000),
        o(:i450, "400万〜500万円", income_now: 4_500_000),
        o(:i600, "500万〜700万円", income_now: 6_000_000),
        o(:i850, "700万〜1,000万円", income_now: 8_500_000),
        o(:i1300, "1,000万円以上", income_now: 13_000_000)
      ]),

      # ===== 2. これからの仕事 =====
      Q.new(key: "work_style", section: "これからの仕事", text: "どんな働き方をしたい？", only: %i[student jobless], options: [
        o(:company, "会社や役所で働く", style: :company),
        o(:startup, "起業する", style: :startup, startup: 1),
        o(:freelance, "フリーランス", style: :freelance),
        o(:parttime, "アルバイト・パートで気楽に", style: :parttime)
      ]),
      Q.new(key: "industry", section: "これからの仕事", only: WORKING_FUTURE,
            text: "なりたい業種は？（社会人は、これから働きたい業種。今のままでいいなら今と同じもの）",
            options: INDUSTRY_OPTIONS.map { |k, l| o(k, l, industry: k) }),
      Q.new(key: "size", section: "これからの仕事", text: "入りたい会社の規模は？（社会人で今のままでいいなら今と同じもの）",
            only: WORKING_FUTURE, options: [
        o(:large, "大企業（1,000人以上）", size: :large),
        o(:mid, "中堅（100〜999人）", size: :mid),
        o(:small, "小さい会社", size: :small),
        o(:any, "こだわらない", size: :any)
      ]),
      Q.new(key: "job_change", section: "これからの仕事", text: "転職するつもりは？", only: WORKING_FUTURE, options: [
        o(:never, "しない（1社で働き続ける）", job_change: 0.01),
        o(:some, "1〜2回はするかも", job_change: 0.035),
        o(:many, "条件が良ければ何回でも", job_change: 0.08)
      ]),
      Q.new(key: "retire", section: "これからの仕事", text: "何歳まで働きたい？", only: WORKING_FUTURE, options: [
        o(:r60, "60歳", retire: 60),
        o(:r65, "65歳", retire: 65),
        o(:r70, "70歳以上", retire: 70),
        o(:now, "できれば今すぐ辞めたい", retire: 60, work_hate: 1)
      ]),
      Q.new(key: "side_job", section: "これからの仕事", text: "副業はする？", only: WORKING_FUTURE, options: [
        o(:hard, "ガッツリやる", side_job: 2),
        o(:little, "少しやる", side_job: 1),
        o(:none, "しない", side_job: 0)
      ]),

      # ===== B. 性格・考え方（間接） =====
      Q.new(key: "homework", section: "ふだんのこと", text: "夏休みの宿題、いつ終わらせてた？", options: [
        o(:first, "最初の1週間で終わらせる", c: 2, patience: 1),
        o(:steady, "コツコツ進める", c: 1),
        o(:last, "最終日にまとめて", c: -1, patience: -1),
        o(:never, "やってない", c: -2, patience: -1)
      ]),
      Q.new(key: "meetup", section: "ふだんのこと", text: "待ち合わせには何分前に着く？", options: [
        o(:early, "15分前", c: 2),
        o(:just, "ちょうど", c: 0.5),
        o(:late, "5分遅れる", c: -1),
        o(:wait, "相手が待つもの", c: -2, a: -1)
      ]),
      Q.new(key: "trip_prep", section: "ふだんのこと", text: "旅行の前日にしていることは？", options: [
        o(:plan, "しおりを作る", c: 2, n: 0.5),
        o(:check, "持ち物だけ確認する", c: 1),
        o(:none, "当日考える", c: -1, o: 0.5)
      ]),
      Q.new(key: "party", section: "ふだんのこと", text: "知らない人ばかりの打ち上げに誘われたら？", options: [
        o(:talk, "行って自分から話しかける", e: 2, mote: 0.5),
        o(:corner, "行くけど端にいる", e: 0),
        o(:decline, "断る", e: -2)
      ]),
      Q.new(key: "free_day", section: "ふだんのこと", text: "休日の予定が急になくなったら？", options: [
        o(:invite, "誰かを誘う", e: 2, social: 0.5),
        o(:solo, "1人で出かける", e: 0, o: 1),
        o(:sleep, "やった、寝る", e: -1)
      ]),
      Q.new(key: "group", section: "ふだんのこと", text: "グループワークで最初にすることは？", options: [
        o(:lead, "仕切る", e: 1, c: 1),
        o(:idea, "アイデアを出す", o: 1, e: 1),
        o(:watch, "様子を見る", e: -1, a: 1),
        o(:sleep, "寝る", c: -2)
      ]),
      Q.new(key: "karaage", section: "ふだんのこと", text: "最後の1個のからあげ、どうする？", options: [
        o(:give, "譲る", a: 2, mote: 0.3),
        o(:janken, "じゃんけんで決める", a: 0.5),
        o(:eat, "黙って食べる", a: -2)
      ]),
      Q.new(key: "menu", section: "ふだんのこと", text: "いつもの店で、初めてのメニューを頼む？", options: [
        o(:often, "よく頼む", o: 2),
        o(:sometimes, "たまに", o: 0.5),
        o(:same, "毎回同じものを頼む", o: -1.5)
      ]),
      Q.new(key: "destination", section: "ふだんのこと", text: "旅行先を選ぶときは？", options: [
        o(:classic, "定番の観光地", o: -1),
        o(:hidden, "人の少ない穴場", o: 1),
        o(:wild, "誰も行かない秘境", o: 2, risk: 1, abroad_risk: 1)
      ]),
      Q.new(key: "test_night", section: "ふだんのこと", text: "大事な結果が出る前の夜、眠れる？", options: [
        o(:sound, "ぐっすり眠れる", n: -2),
        o(:bit, "少し気になる", n: 0),
        o(:no, "眠れない", n: 2)
      ]),
      Q.new(key: "line", section: "ふだんのこと", text: "送ったLINEに半日返事がないと？", options: [
        o(:fine, "気にしない", n: -1.5, mote: 0.5),
        o(:bit, "少し気になる", n: 0),
        o(:check, "何度も確認する", n: 2, mote: -0.5)
      ]),
      Q.new(key: "time_pref", section: "ふだんのこと", text: "今すぐ1万円もらうか、1年後に1万2千円もらうか", options: [
        o(:now, "今すぐ1万円", patience: -2),
        o(:later, "1年後に1万2千円", patience: 2)
      ]),
      Q.new(key: "risk_pref", section: "ふだんのこと", text: "確実に5万円もらうか、50%の確率で12万円もらうか", options: [
        o(:safe, "確実に5万円", risk: -1.5),
        o(:bet, "50%で12万円に賭ける", risk: 1.5)
      ]),

      # ===== C. お金 =====
      Q.new(key: "otoshidama", section: "お金", text: "臨時のお金（お年玉・ボーナスなど）が入ったら？", options: [
        o(:save, "ほとんど貯金する", saving: 2),
        o(:half, "半分くらい使う", saving: 0.5),
        o(:spend, "すぐ使い切る", saving: -2)
      ]),
      Q.new(key: "sale", section: "お金", text: "セール品を見つけたら？", options: [
        o(:need, "必要なら買う", impulse: -1.5),
        o(:maybe, "とりあえず買ってみる", impulse: 1),
        o(:always, "セールというだけで買う", impulse: 2)
      ]),

      # ===== D. 趣味 =====
      Q.new(key: "hobbies", section: "趣味", text: "趣味は？（いくつでも）", multi: true, options: [
        o(:game, "ゲーム", hobby: :game),
        o(:sports, "スポーツ", hobby: :sports),
        o(:music, "音楽（聴く・演奏）", hobby: :music),
        o(:reading, "読書", hobby: :reading),
        o(:making, "プログラミング・ものづくり", hobby: :making),
        o(:cooking, "料理", hobby: :cooking, mote: 0.3),
        o(:oshi, "推し活", hobby: :oshi),
        o(:outdoor, "山・海・バイクなどのアウトドア", hobby: :outdoor),
        o(:sns, "SNS・動画", hobby: :sns),
        o(:none, "特になし", hobby: :none)
      ]),
      Q.new(key: "hobby_hours", section: "趣味", text: "趣味に使う時間は週に何時間？", options: [
        o(:h2, "3時間未満", hobby_hours: 2),
        o(:h6, "3〜10時間", hobby_hours: 6),
        o(:h15, "10〜20時間", hobby_hours: 15),
        o(:h25, "20時間以上", hobby_hours: 25)
      ]),
      Q.new(key: "hobby_money", section: "趣味", text: "趣味に使うお金は月にいくら？", options: [
        o(:m3, "5千円未満", hobby_money: 3_000),
        o(:m12, "5千〜2万円", hobby_money: 12_000),
        o(:m35, "2万〜5万円", hobby_money: 35_000),
        o(:m70, "5万円以上", hobby_money: 70_000)
      ]),
      Q.new(key: "gacha", section: "趣味", text: "ガチャやギャンブルに使うお金は月にいくら？", options: [
        o(:none, "使わない"),
        o(:gacha_s, "ガチャに5千円くらいまで", gacha: 3_000),
        o(:gacha_m, "ガチャに3万円くらいまで", gacha: 15_000),
        o(:gamble, "競馬などのギャンブルに3万円くらいまで", gamble: 15_000, risk: 0.5),
        o(:both, "どっちも5万円以上（青天井）", gacha: 30_000, gamble: 30_000, risk: 1, impulse: 1)
      ]),

      # ===== E. 人間関係 =====
      Q.new(key: "worry", section: "人間関係", text: "悩みがあるとき、どうする？", options: [
        o(:soon, "すぐ誰かに話す", social: 2),
        o(:later, "しばらくしてから話す", social: 1),
        o(:never, "誰にも言わない", social: -2)
      ]),
      Q.new(key: "mirror", section: "人間関係", text: "出かける前に鏡を見る時間は？", options: [
        o(:no, "ほぼ見ない", mote: -1),
        o(:hair, "寝ぐせだけ直す", mote: 0),
        o(:full, "しっかり整える", mote: 1.5, c: 0.5)
      ]),
      Q.new(key: "birthday", section: "人間関係", text: "友達の誕生日、覚えてる？", options: [
        o(:all, "ほとんど覚えてる", mote: 1, a: 1, social: 0.5),
        o(:close, "仲がいい人だけ", mote: 0.3),
        o(:no, "自分の誕生日も怪しい", mote: -0.5, c: -0.5)
      ]),

      # ===== F. 生活習慣 =====
      Q.new(key: "sleep", section: "生活習慣", text: "平均の睡眠時間は？", options: [
        o(:s5, "5時間以下", sleep: 5),
        o(:s6, "6時間くらい", sleep: 6),
        o(:s7, "7時間くらい", sleep: 7),
        o(:s8, "8時間くらい", sleep: 8),
        o(:s9, "9時間以上", sleep: 9)
      ]),
      Q.new(key: "exercise", section: "生活習慣", text: "運動の頻度は？", options: [
        o(:none, "ほぼしない", exercise: 0),
        o(:weekly, "週に1〜2回", exercise: 1),
        o(:often, "週に3回以上", exercise: 2)
      ]),
      Q.new(key: "conbini", section: "生活習慣", text: "コンビニで晩ごはんを選ぶなら？", options: [
        o(:salad, "サラダとおにぎり", diet: 1),
        o(:bento, "お弁当", diet: 0),
        o(:junk, "カップ麺とお菓子", diet: -1)
      ]),
      Q.new(key: "ramen", section: "生活習慣", text: "ラーメンのスープ、どうする？", options: [
        o(:leave, "ほとんど残す", salt: -1),
        o(:half, "半分くらい飲む", salt: 0),
        o(:all, "飲み干す", salt: 1)
      ]),
      Q.new(key: "sugar", section: "生活習慣", text: "1日に飲むジュースやエナドリは？", options: [
        o(:zero, "0本", sugar: 0),
        o(:one, "1本くらい", sugar: 1),
        o(:many, "3本以上", sugar: 2)
      ]),
      Q.new(key: "smoke", section: "生活習慣", text: "タバコは？（今、または大人になったら）", options: [
        o(:never, "吸わない", smoke_p: 0.02),
        o(:probably_not, "たぶん吸わない", smoke_p: 0.10),
        o(:maybe, "ときどき吸う・吸うかもしれない", smoke_p: 0.45),
        o(:yes, "毎日吸う・吸うと思う", smoke_p: 0.85)
      ]),
      Q.new(key: "drink", section: "生活習慣", text: "お酒は？（今、または大人になったら）", options: [
        o(:none, "飲まない", drink: :none),
        o(:moderate, "付き合い程度", drink: :moderate, social: 0.3),
        o(:heavy, "毎日たくさん飲む", drink: :heavy)
      ]),

      # ===== G. 事故のリスク =====
      Q.new(key: "commute", section: "移動・旅行", text: "ふだんの移動・通勤の手段は？", options: [
        o(:train, "電車・バス", commute: :train),
        o(:car, "車", commute: :car),
        o(:bike, "バイク", commute: :bike),
        o(:bicycle, "自転車・徒歩", commute: :bicycle),
        o(:remote, "在宅勤務", commute: :remote)
      ]),
      Q.new(key: "yellow", section: "移動・旅行", text: "黄色信号になったら？", options: [
        o(:stop, "止まる", driving: 0.8, c: 0.5),
        o(:depends, "状況による", driving: 1.0),
        o(:go, "加速して渡る", driving: 1.6, risk: 0.5, c: -0.5)
      ]),
      Q.new(key: "abroad", section: "移動・旅行", text: "海外にはどれくらい行きたい？", options: [
        o(:no, "行かない", abroad: 0),
        o(:sometimes, "たまに旅行する", abroad: 1),
        o(:yearly, "毎年行く", abroad: 2, o: 0.5),
        o(:live, "海外に住みたい", abroad: 3, o: 1)
      ]),

      # ===== H. チェック =====
      Q.new(key: "attention", section: "最後に", text: "この質問では「ときどき」を選んでください", options: [
        o(:always, "いつも", attention_fail: 1),
        o(:sometimes, "ときどき"),
        o(:rarely, "たまに", attention_fail: 1),
        o(:never, "まったく", attention_fail: 1)
      ])
    ].freeze

    BY_KEY = LIST.to_h { |q| [q.key, q] }.freeze

    def self.find(key) = BY_KEY[key]

    def self.sections
      LIST.group_by(&:section)
    end

    # 昔の回答（年齢などを聞く前の版）を今の形にそろえる
    def self.upgrade(answers)
      a = answers.transform_keys(&:to_s)
      if a.key?("status")
        a["region"] = "matsue" unless Stats::AREAS.key?(a["region"].to_s.to_sym) # 島根版より前の回答
        return a
      end
      path = a.delete("path")
      a["age"] ||= "17"
      a["sex"] ||= "other"
      a["status"] = "student_kosen"
      a["edu"] ||= { "univ" => "univ", "grad" => "grad" }.fetch(path.to_s, "kosen")
      a["work_style"] ||= path.to_s == "startup" ? "startup" : "company"
      a["family"] ||= "none"
      a["kids"] ||= "k0"
      a["assets_now"] ||= "zero"
      a["region"] = "matsue" unless Stats::AREAS.key?(a["region"].to_s.to_sym)
      a
    end

    # 平均的な回答（要因分析で「この答えを平均的なものに変えたら」の比較に使う）
    NEUTRAL = {
      "size" => "any", "industry" => "other", "region" => "matsue", "work_style" => "company",
      "job_change" => "some", "retire" => "r65", "side_job" => "none",
      "hobbies" => ["music"], "hobby_hours" => "h6", "hobby_money" => "m12", "gacha" => "none",
      "worry" => "later", "mirror" => "hair", "birthday" => "close",
      "sleep" => "s7", "exercise" => "weekly", "conbini" => "bento", "ramen" => "half",
      "sugar" => "one", "smoke" => "probably_not", "drink" => "moderate",
      "commute" => "train", "yellow" => "depends", "abroad" => "sometimes",
      "time_pref" => "later", "risk_pref" => "safe", "otoshidama" => "half", "sale" => "need",
      "party" => "corner", "test_night" => "bit"
    }.freeze

    # 要因分析で比べる質問と、そのラベル
    FACTOR_QUESTIONS = %w[work_style size industry region retire side_job gacha hobbies sleep exercise
                          smoke drink commute worry].freeze

    def self.group_for(status) = STATUS_GROUP.fetch(status.to_s, :student)

    # その人に出す質問か
    def self.applies?(q, status)
      q.only.nil? || q.only.include?(group_for(status))
    end

    def self.for_status(status) = LIST.select { |q| applies?(q, status) }
  end
end
