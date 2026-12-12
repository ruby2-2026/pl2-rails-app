class DiagnosesController < ApplicationController
  layout "life"

  def new
    @answers = {}
    @missing = []
  end

  def create
    @answers = answer_params
    status = @answers["status"]
    # 今の状況に合わせて出した質問だけを確かめる（出していない質問の答えは保存しない）
    asked = status.present? ? LifeSim::Questions.for_status(status) : LifeSim::Questions::LIST.reject(&:only)
    @answers = @answers.slice(*asked.map(&:key))
    @missing = asked.reject { |q| answered?(q, @answers[q.key]) }.map(&:key)
    if @missing.any?
      flash.now[:alert] = "まだ答えていない質問が#{@missing.size}問あります"
      render :new, status: :unprocessable_entity
      return
    end

    seed = rand(1..999_999)
    result = LifeSim::Analyzer.new(@answers, seed).call
    diagnosis = Diagnosis.create!(answers: @answers, seed: seed, result: result)
    redirect_to diagnosis_path(diagnosis)
  end

  def show
    @diagnosis = Diagnosis.find(params[:id])
    @r = @diagnosis.data
    @stats = @r[:stats]
    if params[:life].present?
      index = params[:life].to_i.clamp(0, LifeSim::Analyzer::RUNS - 1)
      raw = @diagnosis.analyzer.life_detail(index)
      @life = JSON.parse(raw.to_json, symbolize_names: true)
      @reincarnated = index
    else
      @life = @r[:life]
    end
  end

  # 転生ガチャ：1万通りのうちの別の人生をランダムに引く
  def reincarnate
    diagnosis = Diagnosis.find(params[:id])
    redirect_to diagnosis_path(diagnosis, life: rand(LifeSim::Analyzer::RUNS), anchor: "life")
  end

  def sources; end

  private

  def answered?(q, value)
    if q.number
      value.to_s.match?(/\A\d+\z/) && value.to_i.between?(q.number[:min], q.number[:max])
    else
      Array(value).reject(&:blank?).any?
    end
  end

  def answer_params
    permitted = LifeSim::Questions::LIST.map { |q| q.multi ? { q.key => [] } : q.key }
    params.fetch(:answers, {}).permit(*permitted).to_h.transform_values do |v|
      v.is_a?(Array) ? v.reject(&:blank?) : v
    end
  end
end
