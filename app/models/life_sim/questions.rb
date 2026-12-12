# 40問のアンケート
# fx に書いた値が Profile に足し込まれる（性格は c:勤勉性 e:外向性 a:協調性 o:開放性 n:神経症傾向）
module LifeSim
  module Questions
    Q = Struct.new(:key, :section, :text, :options, :multi, keyword_init: true)
    O = Struct.new(:key, :label, :fx, keyword_init: true)

    def self.o(key, label, fx = {})
      O.new(key: key.to_s, label: label, fx: fx)
    end

    LIST = [
      # ===== A. 進路・仕事 =====
      Q.new(key: "path", section: "進路・仕事", text: "卒業後の進路は？", options: [
        o(:job, "高専を出て就職", edu: :kosen),
        o(:univ, "大学に編入して就職", edu: :univ),
        o(:grad, "大学院まで行く", edu: :grad),
        o(:startup, "起業する", edu: :kosen, startup: 1)
      ]),
      Q.new(key: "size", section: "進路・仕事", text: "働きたい会社の規模は？", options: [
        o(:large, "大企業（1,000人以上）", size: :large),
        o(:mid, "中堅（100〜999人）", size: :mid),
        o(:small, "小さい会社", size: :small),
        o(:any, "こだわらない", size: :mid)
      ]),
      Q.new(key: "industry", section: "進路・仕事", text: "なりたい業種は？", options: [
        o(:it, "IT・ソフトウェア", industry: :it),
        o(:mfg, "製造・メーカー", industry: :mfg),
        o(:infra, "電力・ガスなどインフラ", industry: :infra),
        o(:finance, "金融", industry: :finance),
        o(:public, "公務員", industry: :public),
        o(:other, "その他", industry: :other)
      ]),
      Q.new(key: "region", section: "進路・仕事", text: "働きたい場所は？", options: [
        o(:tokyo, "東京", region: :tokyo),
        o(:metro, "大阪・名古屋などの大都市", region: :metro),
        o(:local, "地元（島根など）", region: :local),
        o(:abroad, "海外", region: :abroad, abroad: 3)
      ]),
      Q.new(key: "job_change", section: "進路・仕事", text: "転職するつもりは？", options: [
        o(:never, "しない（1社で働き続ける）", job_change: 0.01),
        o(:some, "1〜2回はするかも", job_change: 0.035),
        o(:many, "条件が良ければ何回でも", job_change: 0.08)
      ]),
      Q.new(key: "retire", section: "進路・仕事", text: "何歳まで働きたい？", options: [
        o(:r60, "60歳", retire: 60),
        o(:r65, "65歳", retire: 65),
        o(:r70, "70歳以上", retire: 70),
        o(:now, "できれば今すぐ辞めたい", retire: 60, work_hate: 1)
      ]),
      Q.new(key: "side_job", section: "進路・仕事", text: "副業はする？", options: [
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
      Q.new(key: "test_night", section: "ふだんのこと", text: "テストが返ってくる前の夜、眠れる？", options: [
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
      Q.new(key: "otoshidama", section: "お金", text: "お年玉をもらったら？", options: [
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
      Q.new(key: "smoke", section: "生活習慣", text: "大人になったら、タバコは？", options: [
        o(:never, "吸わない", smoke_p: 0.02),
        o(:probably_not, "たぶん吸わない", smoke_p: 0.10),
        o(:maybe, "吸うかもしれない", smoke_p: 0.45),
        o(:yes, "吸うと思う", smoke_p: 0.85)
      ]),
      Q.new(key: "drink", section: "生活習慣", text: "大人になったら、お酒は？", options: [
        o(:none, "飲まない", drink: :none),
        o(:moderate, "付き合い程度", drink: :moderate, social: 0.3),
        o(:heavy, "毎日たくさん飲む", drink: :heavy)
      ]),

      # ===== G. 事故のリスク =====
      Q.new(key: "commute", section: "移動・旅行", text: "将来の通勤手段は？", options: [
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

    # 平均的な回答（要因分析で「この答えを平均的なものに変えたら」の比較に使う）
    NEUTRAL = {
      "path" => "job", "size" => "mid", "industry" => "other", "region" => "metro",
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
    FACTOR_QUESTIONS = %w[path size industry region retire side_job gacha hobbies sleep exercise
                          smoke drink commute worry].freeze
  end
end
